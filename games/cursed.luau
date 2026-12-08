--[[
    NSMW · CURSED BLADE
    place 76864623342260  (sub-place "Ugc" of Cursed Blade [ALPHA])
    owner: natsyn

    WHAT IS PROVEN ON THE LIVE CLIENT

      COMBAT PATH
        BaseSkill.Fire("Enter", CFrame, combo) sends
        PlayerReplicated:FireServer("TrigerSkill", id, "Enter", CFrame, combo).
        The server applies the hit from the CFrame we pass, NOT from the
        player's real position. A player standing 380 studs away still lands
        hits on a boss because the CFrame points at the boss hitbox. There is
        no range check on the server.

      PER-HIT DAMAGE IS SERVER-SIDE
        Setting cPlayer.atk or skill.atk to x1000 changes nothing: every hit
        still deals the server's number (8 on a normal mob, 7 on an armoured
        quality-4 boss).

      HIT RATE
        Measured on this client: one cast per rendered frame sustains about
        13 hits/second, while shoving several casts into a single packet gets
        the extras dropped. Bigger batches are not a multiplier. The farm
        therefore sends exactly one cast per frame.

      BOSS PHASES
        A quality-4 boss goes invulnerable around 35% HP. A target whose HP
        stops moving for immuneMs is blacklisted and the farm retargets.

    WHAT THIS HUB DOES
      Farm      batched TrigerSkill(101) at the selected mob's hitbox, from
                wherever the player happens to stand.
      Combat    live DPS / hit / damage-taken meter read from the player
                entity's Atk and Hurt events.
      Character exp / power / agile / wisdom / reset points / world / bag.
      Data      config module sizes, task list, manager dump.
      Automate  reward claims and world-task start/track through GameMgr.
]]

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local function getLP() return Players.LocalPlayer end

local RF      = game:GetService("ReplicatedFirst")
local Scripts = RF:WaitForChild("Scripts")

------------------------------------------------------------------
-- STATE  (survives reloads; a new generation retires old loops)
------------------------------------------------------------------
local G = getgenv()
G.CURSED = G.CURSED or {}
local S = G.CURSED
G.NSMW = S

S.gen = (S.gen or 0) + 1
local MYGEN = S.gen

if S.farmConn then pcall(function() S.farmConn:Disconnect() end) end
if S.hudConn then pcall(function() S.hudConn:Disconnect() end) end
if S.keyConn then pcall(function() S.keyConn:Disconnect() end) end
if S.dropConn then pcall(function() S.dropConn:Disconnect() end) end
if S.taskConn then pcall(function() S.taskConn:Disconnect() end) end
if S.autoConn then pcall(function() S.autoConn:Disconnect() end) end
if S.mainWindow then pcall(function() S.mainWindow:Remove() end) end
if S.hudWindow then pcall(function() S.hudWindow:Remove() end) end

S.farmOn       = S.farmOn ~= false   -- on by default: farms any Entity in the map, idles when none
S.targetMode   = S.targetMode or "Nearest"
S.minQuality   = S.minQuality or "All"
S.castsPerTick = tonumber(S.castsPerTick) or 1
S.burstEvery   = tonumber(S.burstEvery) or 0
-- One cast per frame measured at ~13 hits/s; larger per-packet batches are
-- dropped. Migrate saves written by the first build so the default is right.
if S.paceVersion ~= 2 then
    S.castsPerTick = 1
    S.burstEvery = 0
    S.paceVersion = 2
end
S.immuneMs     = tonumber(S.immuneMs) or 2500
S.safeHp       = tonumber(S.safeHp) or 30
S.extraSkills  = S.extraSkills == true
S.autoRetarget = S.autoRetarget ~= false
S.hudVisible   = S.hudVisible ~= false
S.hudNeedsCtrl = S.hudNeedsCtrl ~= false
S.hudKey       = S.hudKey or Enum.KeyCode.H
S.windowKey    = S.windowKey or Enum.KeyCode.U
S.layoutKey    = S.layoutKey or Enum.KeyCode.J
S.autoMap      = S.autoMap ~= false   -- on: enter S.mapId when idling in lobby / no player entity
S.mapId        = tonumber(S.mapId) or 1001

-- PROGRESSION state lives up here because the Character tab is built before the
-- big defaults block further down, and its labels read these tables on first paint.
S.autoAttr       = S.autoAttr ~= false
S.attrSplit      = S.attrSplit or "All Power"
S.attrStat       = S.attrStat or {}
S.attrStat.spent = tonumber(S.attrStat.spent) or 0
S.attrStat.last  = S.attrStat.last or "-"
S.autoTalent     = S.autoTalent ~= false
S.talentStat     = S.talentStat or {}
S.talentStat.spent = tonumber(S.talentStat.spent) or 0
S.talentStat.last  = S.talentStat.last or "-"
S.autoTaskRepop  = S.autoTaskRepop ~= false
-- Measured live on map 1001 at level 20: no repop = ~1.7k exp/min, repop every
-- 25s = ~3.6k exp/min. The spawner drains its queue and then goes quiet, so this
-- is the single biggest throughput knob in the whole hub.
S.taskRepopEvery = tonumber(S.taskRepopEvery) or 20
S.taskStat       = S.taskStat or {}
S.taskStat.repops = tonumber(S.taskStat.repops) or 0
S.taskStat.last   = S.taskStat.last or "-"

-- Sleep profile: a tiny file next to the hub that re-arms the overnight set on
-- every reload/rejoin. Only `enabled` is read this early so the Farm checkbox
-- shows the right state; the settings are applied once the defaults exist.
S.sleepMode    = false
local SLEEP_FILE = "nsmw_sleep.luau"
local function readSleepFile()
    if type(readfile) ~= "function" or type(loadstring) ~= "function" then return nil end
    local ok, src = pcall(readfile, SLEEP_FILE)
    if not ok or type(src) ~= "string" or src == "" then return nil end
    local fn = loadstring(src)
    if not fn then return nil end
    local ok2, t = pcall(fn)
    if ok2 and type(t) == "table" then return t end
    return nil
end
local SLEEP_SAVED = readSleepFile()
if type(SLEEP_SAVED) == "table" and SLEEP_SAVED.enabled == true then
    S.sleepMode = true
end
if type(SLEEP_SAVED) == "table" and tonumber(SLEEP_SAVED.mapId) then
    S.mapId = tonumber(SLEEP_SAVED.mapId)
end

S.meter = S.meter or {}
S.meter.hits  = tonumber(S.meter.hits) or 0
S.meter.dmg   = tonumber(S.meter.dmg) or 0
S.meter.taken = tonumber(S.meter.taken) or 0
S.meter.dps   = tonumber(S.meter.dps) or 0
S.meter.peak  = tonumber(S.meter.peak) or 0

-- Level/exp tracking. The account's whole progression story is "exp in, level up,
-- spend points", so the HUD shows the live rate instead of only a running total.
S.rate = S.rate or {}
S.rate.exp0   = tonumber(S.rate.exp0) or 0
S.rate.t0     = tonumber(S.rate.t0) or 0
S.rate.perMin = tonumber(S.rate.perMin) or 0
S.rate.level  = tonumber(S.rate.level) or 0
S.rate.levelUpAt = tonumber(S.rate.levelUpAt) or 0

local MINQ = { ["All"] = 0, ["1+"] = 1, ["2+"] = 2, ["3+"] = 3, ["4 only"] = 4 }

------------------------------------------------------------------
-- HELPERS
------------------------------------------------------------------
local function fmt(n)
    n = tonumber(n) or 0
    if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
    if n >= 1e3 then return string.format("%.2fk", n / 1e3) end
    return string.format("%.0f", n)
end
local function fmt0(n) return string.format("%.0f", tonumber(n) or 0) end

local function say(text, kind)
    print(("[nsmw] %s"):format(tostring(text)))
    if S.flashHud then pcall(S.flashHud, kind) end
end

local function reqModule(node)
    if not node then return nil end
    local ok, mod = pcall(require, node)
    if ok then return mod end
    return nil
end

local CPmod
local function getCP()
    if not CPmod then
        local obj = Scripts:FindFirstChild("Object")
        local node = obj and obj:FindFirstChild("ClientPlayer")
        if node then CPmod = reqModule(node) end
    end
    return CPmod and CPmod.cPlayer
end

local mgrCache = {}
local function getManager(name)
    if mgrCache[name] ~= nil then return mgrCache[name] end
    local base = Scripts:FindFirstChild("BaseManager")
    local node = base and base:FindFirstChild(name)
    local mod = node and reqModule(node)
    mgrCache[name] = mod or false
    return mod
end

local DataMgrCached
local function getDataMgr()
    if DataMgrCached ~= nil then return DataMgrCached end
    local m = getManager("DataMgr")
    DataMgrCached = m or false
    return m
end

local function base(key)
    local DM = getDataMgr()
    if not DM then return nil end
    local ok, v = pcall(function() return DM:GetPlayerBaseData(key) end)
    if ok then return v end
    return nil
end

-- DataMgr:GetConfig() BLOCKS on Utility.Context:Wait() the first time a key is
-- requested and the server has not pushed it yet. pcall does not help because the
-- yield is legal - the call simply never returns. Every config read therefore
-- goes through this cache: resolve on a worker thread, serve nil until ready.
local cfgCache, cfgPending = {}, {}
local function configAsync(kind, id)
    local key = kind .. ":" .. tostring(id)
    local hit = cfgCache[key]
    if hit ~= nil then return hit or nil end
    if not cfgPending[key] then
        cfgPending[key] = true
        task.spawn(function()
            local DM = getDataMgr()
            if DM then
                local ok, cfg = pcall(function() return DM:GetConfig(kind, id) end)
                cfgCache[key] = (ok and type(cfg) == "table") and cfg or false
            else
                cfgPending[key] = nil
            end
        end)
    end
    return nil
end
local function itemConfig(id)
    if not id then return nil end
    return configAsync("ItemData", id)
end

-- Utility.Tool carries the exp->level curve. GetPlayerBaseData("level") is dead
-- on this game (always 0), so every level question goes through this module.
local ToolCached
local function getTool()
    if ToolCached ~= nil then return ToolCached end
    local obj = Scripts:FindFirstChild("Object")
    local util = obj and obj:FindFirstChild("Utility")
    local node = util and util:FindFirstChild("Tool")
    local mod = node and reqModule(node)
    ToolCached = mod or false
    return mod
end

-- DataMgr:GetConfig() BLOCKS on Utility.Context:Wait() the first time a config
-- key is requested and the server has not pushed it yet. pcall does not help:
-- the yield is legal, so the call just never returns. Calling the game's level
-- helper during UI build therefore wedged the entire script, and because the
-- farm loop is created at the very end of the file it never existed at all
-- (symptom: hub window paints, farmConn dead, zero hits).
--
-- The level is therefore computed locally. The thresholds below are the exact
-- EntityStateData.level_up_exp values pulled from the server (config id == level,
-- exp needed to REACH that level). A hand-guessed curve previously read 4 levels
-- too high, which made auto-attributes stop 9 points short of the real budget.
local LEVEL_CURVE = {
    0, 525, 1760, 3781, 7184, 12186, 19324, 29377, 43181, 61693,
    85990, 117506, 157384, 207736, 269997, 346462, 439268, 551295, 685171, 843709,
    1068452, 1266791, 1505886, 1782121, 2100271, 2465627, 2884037, 3361958, 3906516, 4525555,
    5227707, 6022453, 6920204, 7932368, 9071444, 10351102, 11786287, 13393314, 15189984, 17195698,
    19431585, 21920633, 24687838, 27760352, 31167650, 34941702, 39117163, 43731569, 48825548, 54443049,
    60631577, 67442453, 74931085, 83157255, 92185426, 102085074, 112931028, 124803843, 137790190, 151983272,
    167483262, 184397773, 202842353, 222941007, 244826756, 268642228, 294540275, 322684640, 353250655, 386425977,
    422411373, 461421545, 503686007, 549450006, 598975501, 652542189, 710448601, 773013244, 840575820, 913498502,
    992167287, 1076993420, 1168414896, 1266898039, 1372939179, 1487066404, 1609841412, 1741861466, 1883761448, 2036216018,
    2199941895, 2375700249, 2564299226, 2766596596, 2983502544, 3215982602, 3465060730, 3731822558, 4017418792, 4323068790,
}
local function levelFromExp(exp)
    exp = tonumber(exp) or 0
    local lv = 1
    for i = 2, #LEVEL_CURVE do
        if exp >= LEVEL_CURVE[i] then lv = i else break end
    end
    return lv
end

-- Exp still needed to reach the next level, for the HUD.
local function expToNext(exp)
    exp = tonumber(exp) or 0
    local lv = levelFromExp(exp)
    local nxt = LEVEL_CURVE[lv + 1]
    if not nxt then return 0 end
    return math.max(0, nxt - exp)
end

-- The game's own helper reads _G.DataMgr, which the live client never sets
-- (ReplicatedFirst.Main does not run here), so it always errors. Try once in the
-- background anyway in case a future build fixes it; the local curve is the
-- source of truth until then.
local levelFnTried = false
local function playerLevel()
    local exp = tonumber(base("exp")) or 0
    if not levelFnTried then
        levelFnTried = true
        task.spawn(function()
            local T = getTool()
            if not T then return end
            local ok, lv = pcall(function() return T:GetLevelWithExp(exp) end)
            if ok and tonumber(lv) then S.levelOverride = tonumber(lv) end
        end)
    end
    return levelFromExp(exp)
end

-- Exp rate: sampled over a rolling window so a burst of kills does not make the
-- number lie. This is the metric that tells whether repop tuning actually helped.
local function sampleRate()
    local exp = tonumber(base("exp")) or 0
    local now = os.clock()
    local r = S.rate
    if r.t0 == 0 then
        r.exp0, r.t0 = exp, now
        return 0
    end
    local dt = now - r.t0
    -- A short window reports 0 whenever the sample lands between two kills, which
    -- makes the HUD flap between 250k and 0. Keep a 60s window so the number is
    -- the real sustained rate, and only refresh every 10s.
    if dt < 10 then return r.perMin end
    local gained = exp - r.exp0
    if gained < 0 then gained = 0 end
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
    if not hum or hum.Health <= 0 then return nil end
    local part = m.PrimaryPart or hum.RootPart or m:FindFirstChildWhichIsA("BasePart", true)
    if not part then return nil end
    return {
        model = m,
        hum = hum,
        part = part,
        quality = tonumber(m:GetAttribute("quality")) or 0,
    }
end

------------------------------------------------------------------
-- METER  (reads the player entity's own Atk / Hurt events)
------------------------------------------------------------------
local Meter = { window = {}, lastHit = 0 }
S.meter = S.meter or {}

local function meterHit(dmg)
    local v = tonumber(dmg)
    if not v and type(dmg) == "table" then
        local ok, g = pcall(function() return dmg:GetValue() end)
        if ok then v = tonumber(g) end
    end
    if not v then return end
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
    for _, e in ipairs(Meter.window) do sum += e.d end
    local first = Meter.window[1] and Meter.window[1].t or t
    local span = math.max(1, math.min(3, t - first))
    m.dps = sum / span
    if m.dps > m.peak then m.peak = m.dps end
end

local function meterTaken(dmg)
    local v = tonumber(dmg)
    if not v and type(dmg) == "table" then
        local ok, g = pcall(function() return dmg:GetValue() end)
        if ok then v = tonumber(g) end
    end
    if v then S.meter.taken += v end
end

local Farm = { target = nil, lastHp = nil, lastChange = 0, nextFire = 0, blacklist = {}, hookedMe = nil,
    lastGoodWorld = nil, goodAt = 0 }

local function ensureMeterHooks()
    local me = getCP()
    if not me or me == Farm.hookedMe then return end
    Farm.hookedMe = me
    pcall(function()
        me:AddEvent("Atk", function(dmg) meterHit(dmg) end)
    end)
    pcall(function()
        me:AddEvent("Hurt", function(dmg) meterTaken(dmg) end)
    end)
end

------------------------------------------------------------------
-- BOOTSTRAP  (revive cPlayer / re-enter a map when the game stalls)
------------------------------------------------------------------
local Boot = { lastTry = 0, lastMap = 0, lobbyTries = 0, bodyAt = 0, bodyTry = 0 }

-- The live client sometimes fails to build its own ClientPlayer because the
-- TopHud child module errors. When that happens the game's Context lock never
-- clears and no skill can fire. If TopHud cannot be required, drop it (its
-- billboard HUD is cosmetic) so the rest of ClientPlayer can construct.
local function buildClientPlayer()
    local obj = Scripts:FindFirstChild("Object")
    local node = obj and obj:FindFirstChild("ClientPlayer")
    if not node then return nil end
    local CP = reqModule(node)
    if not CP then return nil end
    if CP.cPlayer then return CP.cPlayer end

    local th = node:FindFirstChild("TopHud")
    if th then
        local ok = pcall(require, th)
        if not ok then pcall(function() th:Destroy() end) end
    end

    local env = (type(getrenv) == "function") and getrenv() or nil
    local GG = env and env._G
    local data = { blood = 100, atk = 3, speed = 16, getScore = 1, maxEnergy = 100 }
    if GG and type(GG.New) == "function" then
        pcall(function() GG.New("ClientPlayer")(data) end)
    elseif GG and type(GG.Type) == "function" then
        local okc, cls = pcall(function() return GG.Type("ClientPlayer") end)
        if okc and type(cls) == "table" then
            pcall(function()
                local inst = setmetatable({}, cls)
                inst:new(data)
            end)
        end
    end
    return CP.cPlayer
end

------------------------------------------------------------------
-- MAP SWITCHING
------------------------------------------------------------------
-- The only reliable way into a main-story map is: be in the LOBBY place, call
-- ChallengeMap, then PlayerRespawn. Calling ChallengeMap from inside a sub-place
-- kills the local character and leaves `world` untouched, and teleporting
-- straight to the sub-place placeId wedges the client on the load screen
-- forever. So a map request is written to disk, the client is sent to the
-- lobby, and the request is executed there on the next boot.
local LOBBY_PLACE = 112107733863518
local MAP_FILE = "nsmw_map.luau"

local MAP_LIST = {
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
}
local MAP_LABELS = {}
for _, row in ipairs(MAP_LIST) do
    MAP_LABELS[#MAP_LABELS + 1] = string.format("%d  %s", row[1], row[2])
end

local function readMapFile()
    if type(readfile) ~= "function" or type(loadstring) ~= "function" then return nil end
    local ok, src = pcall(readfile, MAP_FILE)
    if not ok or type(src) ~= "string" or src == "" then return nil end
    local fn = loadstring(src)
    if not fn then return nil end
    local ok2, t = pcall(fn)
    if ok2 and type(t) == "table" and tonumber(t.id) then return tonumber(t.id) end
    return nil
end

local function writeMapFile(id)
    if type(writefile) ~= "function" then return false end
    if id then
        return pcall(writefile, MAP_FILE, string.format("return { id = %d }\n", id))
    end
    if type(delfile) == "function" then return pcall(delfile, MAP_FILE) end
    return pcall(writefile, MAP_FILE, "return {}\n")
end

local MAP_SAVED = readMapFile()
if MAP_SAVED then S.mapId = MAP_SAVED end

-- Ask for a map. Handles the three cases: already there, sitting in the lobby,
-- or stuck inside a sub-place (which needs a lobby round-trip).
function S.requestMap(id)
    id = tonumber(id) or tonumber(S.mapId)
    if not id then return false end
    if tonumber(S.mapId) ~= id then S.safePos = nil end
    S.mapId = id
    writeMapFile(id)
    local w = tonumber(base("world"))
    local GM = getManager("GameMgr")
    if not GM then return false end
    if w == id then
        -- already on the map: only a body is missing, and PlayerRespawn is enough
        local lp = getLP()
        if lp and not lp.Character then pcall(function() GM:PlayerRespawn({}) end) end
        writeMapFile(nil)
        return true
    end
    if w == 1000 then
        -- lobby: the normal path, executed by autoMapTick
        Boot.lastMap = 0
        return true
    end
    -- sub-place: ChallengeMap cannot move us from here, go back to the lobby
    local ok = pcall(function()
        game:GetService("TeleportService"):Teleport(LOBBY_PLACE, getLP())
    end)
    if not ok then writeMapFile(nil) end
    return ok
end

-- When farm is on but we sit in the lobby (world 1000) with no entity, ask the
-- game's own ChallengeMap to load the configured map. ChallengeMap only loads
-- the world; the character still has to be spawned afterwards.
local function autoMapTick()
    if not S.farmOn then return end
    local w = tonumber(base("world"))
    if w ~= 1000 then
        Boot.lastMap = 0
        Boot.lobbyTries = 0
        return
    end
    if S.autoMap == false and not readMapFile() then return end
    local now = os.clock()
    if now - Boot.lastMap < 15 then return end
    Boot.lastMap = now
    local GM = getManager("GameMgr")
    if not GM then return end
    local lv = math.max(1, playerLevel())
    local ok = pcall(function() GM:ChallengeMap({ id = S.mapId, level = lv }) end)
    if ok then
        writeMapFile(nil)
        say(string.format("entering map %d (level %d)", S.mapId, lv), "info")
        -- the world swap drops the body; respawn a moment later
        task.spawn(function()
            task.wait(4)
            if tonumber(base("world")) ~= 1000 then
                pcall(function() GM:PlayerRespawn({}) end)
            end
        end)
    end
end

------------------------------------------------------------------
-- PROGRESSION: attributes, talents, quest mob upkeep
------------------------------------------------------------------
local ATTR_SPLITS = {
    ["All Power"]   = { power = 1.0, agile = 0.0, wisdom = 0.0 },
    ["Power 2/3"]   = { power = 2 / 3, agile = 1 / 6, wisdom = 1 / 6 },
    ["Power/Agile"] = { power = 0.5, agile = 0.5, wisdom = 0.0 },
}

-- Total attribute points the game grants: (level-1)*3. The panel computes the
-- same number in ChackSurplusPoint, so this mirrors it exactly.
local function attrBudget()
    local lv = playerLevel()
    return math.max(0, (lv - 1) * 3)
end

local function attrSpent()
    return (tonumber(base("power")) or 0)
        + (tonumber(base("agile")) or 0)
        + (tonumber(base("wisdom")) or 0)
end

-- Spend every unspent attribute point. AddAttribute takes a table of deltas and
-- the server rejects an overspend, so the split is clamped to what is left.
function S.spendAttributes()
    local GM = getManager("GameMgr")
    if not GM then return 0 end
    local free = attrBudget() - attrSpent()
    if free <= 0 then return 0 end
    local split = ATTR_SPLITS[S.attrSplit] or ATTR_SPLITS["All Power"]
    local power = math.floor(free * split.power)
    local agile = math.floor(free * split.agile)
    local wisdom = free - power - agile
    if wisdom < 0 then wisdom = 0 end
    local sent = 0
    local ok = pcall(function()
        GM:AddAttribute({ power = power, agile = agile, wisdom = wisdom })
    end)
    if ok then sent = power + agile + wisdom end
    if sent > 0 then
        S.attrStat.spent += sent
        S.attrStat.last = string.format("+%d (p%d a%d w%d)", sent, power, agile, wisdom)
        say(string.format("attributes: +%d power, +%d agile, +%d wisdom", power, agile, wisdom), "success")
    end
    return sent
end

-- Activate every talent the account has already unlocked. AddTalent only accepts
-- ids in state 2 ("available"); state 3 is already active, state 1 is locked.
-- Cheapest tiers are taken first so the point budget buys the most tiers.
-- Talent pricing, read from DataMgr.DataChange.UpSate: a talent in tier i costs
-- TALENT_COST[i] points, and tier i only unlocks once the accumulated cost of
-- every earlier tier reaches TALENT_GATE[i].
local TALENT_COST = { 5, 10, 20, 30, 50 }
local TALENT_GATE = { 0, 10, 30, 80, 130 }

function S.spendTalents()
    local DM = getDataMgr()
    local GM = getManager("GameMgr")
    if not DM or not GM then return 0 end
    local ok, t = pcall(function() return DM:GetTalent() end)
    if not ok or type(t) ~= "table" then return 0 end

    -- Only ask for what the points actually pay for. Firing every state-2 id
    -- regardless (the old behaviour) meant 24 hopeless requests per poll: the
    -- server refuses them, they were then remembered as "tried" forever, and
    -- real upgrades unlocked later by a level-up were never requested at all.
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
                local cost = TALENT_COST[lvl]
                local gate = TALENT_GATE[lvl]
                if type(tier) == "table" and spentSoFar >= gate then
                    local n, taken, cand = 0, 0, {}
                    for id, entry in pairs(tier) do
                        n += 1
                        local st = type(entry) == "table" and entry[2] or 1
                        if st == 2 then cand[#cand + 1] = id
                        elseif st == 3 then taken += 1 end
                    end
                    local affordable = math.floor(math.max(0, points - spentSoFar) / cost)
                    table.sort(cand)
                    for _, id in ipairs(cand) do
                        if taken >= affordable then break end
                        queue[#queue + 1] = { id = id, lvl = lvl }
                        taken += 1
                    end
                    spentSoFar += n * cost
                end
            end
        end
    end
    if #queue == 0 then return 0 end
    table.sort(queue, function(a, b) return a.lvl < b.lvl end)

    -- Point totals rise with every level-up. Anything remembered as "tried" was
    -- tried at the old budget, so a changed signature wipes that memory.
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
            local okAdd = pcall(function() GM:AddTalent(item.id) end)
            if okAdd then added += 1 end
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

-- Re-arm the tracked world task. The spawner in TaskInfo.1001 only keeps mobs on
-- the map while a task is being tracked, and it gives up after a few rounds; a
-- fresh StartWorldTask puts real mobs back. That is the difference between the
-- two placeholder Targets and an actual farm.
function S.repopTask()
    local DM = getDataMgr()
    local GM = getManager("GameMgr")
    if not DM or not GM then return false end
    local ok, tl = pcall(function() return DM:GetPlayerBaseData("taskList") end)
    if not ok or type(tl) ~= "table" then return false end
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
    if not guid then return false end
    local okStart = pcall(function() GM:StartWorldTask(guid) end)
    if okStart then
        S.taskStat.repops += 1
        S.taskStat.last = tostring(id)
    end
    return okStart
end

------------------------------------------------------------------
-- TARGETING
------------------------------------------------------------------
local function pickTarget()
    local folder = workspace:FindFirstChild("Entity")
    if not folder then return nil end
    local pp = playerPos()
    local minQ = MINQ[S.minQuality] or 0
    local now = os.clock()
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
    if not t then return false end
    if not t.model or not t.model.Parent then return false end
    if not t.hum or t.hum.Health <= 0 then return false end
    if not t.part or not t.part.Parent then
        t.part = t.model.PrimaryPart or t.hum.RootPart
            or t.model:FindFirstChildWhichIsA("BasePart", true)
    end
    return t.part ~= nil
end

------------------------------------------------------------------
-- FARM TICK
------------------------------------------------------------------
local function farmTick()
    if not S.farmOn or S.gen ~= MYGEN then return end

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
    if not t then return end

    -- A target whose HP has not moved for immuneMs is phased or unreachable.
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

    if now < Farm.nextFire then return end
    Farm.nextFire = now + math.max(0, S.burstEvery) / 1000

    local slot = me.skillList and me.skillList[101]
    local sk = slot and slot.skill
    if not sk then return end

    local cf = t.part.CFrame * CFrame.new(0, 0, -3)
    local casts = math.max(1, math.floor(S.castsPerTick))
    pcall(function()
        for _ = 1, casts do
            sk:Fire("Enter", cf, 1)
        end
    end)
    -- Remember the last world where a cast actually landed. If a later map wedges
    -- the bag module (skill 101 never binds), the watchdog needs somewhere sane
    -- to send the character back to.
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
                pcall(function() other.skill:Fire("Enter", cf, 1) end)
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
    if now - Meter.lastHit > 1.5 then m.dps = 0 end
end

------------------------------------------------------------------
-- AUTOMATION HELPERS
------------------------------------------------------------------
local REWARD_KINDS = { "DailyReward", "TimeReward", "SkinReward", "PassReward" }

function S.claimReward(kind)
    local GM = getManager("GameMgr")
    if not GM then return false, "no GameMgr" end
    local ok, err = pcall(function() GM:GetReward(kind) end)
    return ok, ok and kind or tostring(err)
end

function S.claimAll()
    local sent, failed = {}, {}
    for _, k in ipairs(REWARD_KINDS) do
        local ok = S.claimReward(k)
        if ok then sent[#sent + 1] = k else failed[#failed + 1] = k end
    end
    return #sent, table.concat(sent, ","), table.concat(failed, ",")
end

function S.startNextTask()
    local GM, NM = getManager("GameMgr"), getManager("NetMgr")
    if not GM or not NM then return false, "no manager" end

    local ok, list = pcall(function() return NM:InvokeServer("GetWorldTask") end)
    if not ok or type(list) ~= "table" then return false, "GetWorldTask failed" end

    local ids = {}
    for k in pairs(list) do ids[#ids + 1] = k end
    table.sort(ids)

    local active = {}
    local tl = base("taskList")
    if type(tl) == "table" then
        local arr = tl._array or tl
        if type(arr) == "table" then
            for _, v in ipairs(arr) do
                if type(v) == "table" and v.guid then active[v.guid] = true end
            end
        end
    end

    for _, id in ipairs(ids) do
        if not active[id] then
            pcall(function() GM:StartWorldTask(id) end)
            pcall(function() GM:TrackTask(id) end)
            return true, tostring(id)
        end
    end
    return false, "no new task"
end

-- Mailbox: GameMgr:GetMail(index) is the exact call the Claim button in
-- MailboxPanel makes. Nothing else is needed — the server moves the
-- attachments into the bag. Verified live: 6 mail -> bag 5 -> 8.
function S.mailKeys()
    local m = base("mail")
    local out = {}
    if type(m) ~= "table" then return out end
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
    if not GM then return 0, 0, 0, "no GameMgr" end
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
        if pcall(function() GM:GetMail(k) end) then sent += 1 end
        task.wait(0.12)
    end
    task.wait(1.2)
    local b1 = base("bag")
    local after = (type(b1) == "table" and b1.count) or before
    local left = #S.mailKeys()
    local closed = #keys - left
    S.mail.claimed += closed
    S.mail.last = string.format("sent %d  mail %d -> %d  bag %d -> %d",
        sent, #keys, left, before, after)
    return sent, closed, after - before, S.mail.last
end

-- Item use: GameMgr:UseItem(bagIndex, amount). Verified live — opening a
-- Legendary Random Item Crate removed it from the bag and dropped a
-- Greater Fort Stone in. Walk the bag backwards because using an entry
-- can shift the indexes below it.
function S.useItemsOnce()
    local GM = getManager("GameMgr")
    if not GM then return 0 end
    S.use = S.use or { total = 0, last = "-" }
    local b = base("bag")
    if type(b) ~= "table" or not b.count then return 0 end
    local cap = math.max(1, tonumber(S.useMaxPerTick) or 5)
    local used = 0
    for i = b.count, 1, -1 do
        if used >= cap then break end
        local it = b[i]
        if type(it) == "table" and it.id then
            local cfg = itemConfig(it.id)
            local t = cfg and tostring(cfg.type) or ""
            local want = (t == "Chest" and S.useChest) or (t == "Potion" and S.usePotion)
            if want and cfg.use == true then
                if pcall(function() GM:UseItem(i, 1) end) then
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

local CONFIGS = {
    "WorldData", "EntityData", "ItemData", "SkillData", "ShopData",
    "WorldDropPool", "TalentData", "WeaponData", "EquipData", "BuffData",
    "TaskData", "CharacterData", "LevelData",
}

local function countConfig(name)
    local obj = Scripts:FindFirstChild("Object")
    local cfg = obj and obj:FindFirstChild("Config")
    local node = cfg and cfg:FindFirstChild(name)
    if not node then return nil end
    local mod = reqModule(node)
    if type(mod) ~= "table" then return nil end
    local n = 0
    for _ in pairs(mod) do n += 1 end
    return n
end

local function taskIds()
    local tl = base("taskList")
    if type(tl) ~= "table" then return "no taskList" end
    local ids, arr = {}, tl._array or tl
    if type(arr) == "table" then
        for _, v in ipairs(arr) do
            if type(v) == "table" then
                ids[#ids + 1] = tostring(v.guid or v.id or "?")
            end
        end
    end
    if #ids > 0 then return table.concat(ids, ", ") end
    return "count=" .. tostring(tl.count)
end

------------------------------------------------------------------
-- IMGUI  (same shell as the Dance Now hub)
------------------------------------------------------------------
local ImGuiURL = "https://raw.githubusercontent.com/RiseBlox/Depthso-Roblox-ImGui/main/ImGui.lua"
local ImGuiURLFallback = "https://github.com/RiseBlox/Depthso-Roblox-ImGui/raw/main/ImGui.lua"

-- HttpGet has no timeout of its own. On a slow/blocked DNS lookup it can sit
-- forever, and because the fetch happens before the boot section, the whole hub
-- (farm loop included) never starts. That is fatal for an overnight farm, so:
--   1. reuse the library already in memory from a previous generation,
--   2. otherwise fetch on a worker thread and give up after a hard deadline.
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

-- A previous generation in this same client already loaded the library; its
-- ScreenGui is rebuilt below, so reusing the table is safe and skips the network.
local ImGui, imguiErr = G.ImGui, nil
if type(ImGui) ~= "table" then
    ImGui, imguiErr = fetchImGui()
end
if type(ImGui) ~= "table" then
    warn("[nsmw] could not load ImGui — " .. tostring(imguiErr))
    return "NSMW CURSED: ImGui unavailable (see console)"
end
G.ImGui = ImGui

-- Shared window shape and About layout. The loader normally sets this before
-- running a game file; a direct run fetches it once from the public repo.
local UI = G.NSMW_UI
if type(UI) ~= "table" then
    local okBody, uiBody = pcall(function()
        return game:HttpGet("https://raw.githubusercontent.com/88vt/nsmw-hub/main/ui/init.luau")
    end)
    if okBody and type(uiBody) == "string" then
        local uiChunk = loadstring(uiBody)
        if uiChunk then
            local okUI, ui = pcall(uiChunk)
            if okUI and type(ui) == "table" then UI = ui end
        end
    end
end
if type(UI) ~= "table" then
    return "NSMW CURSED: ui/init.luau unavailable (load through loader.luau)"
end
G.NSMW_UI = UI

if G.Window and G.Window ~= S.mainWindow then pcall(function() G.Window:Remove() end) end
for k in pairs(ImGui.Windows or {}) do ImGui.Windows[k] = nil end
pcall(function()
    local p = getLP()
    local pg = p and p:FindFirstChild("PlayerGui")
    local old = pg and pg:FindFirstChild("DepsoImGui")
    if old and old ~= ImGui.ScreenGui then old:Destroy() end
end)

local BUILDING = true

local Window, Layout = UI.window(ImGui, {
    game = "Cursed Blade",
    width = 680,
    height = 560,
})
G.Window = Window
S.mainWindow = Window

-- The UI half of this file declares a lot of locals (one per tab, section and
-- refresh closure). Luau caps a function at 200 registers and this chunk blew
-- past it ("Out of local registers ... setQuest"), so the whole UI build lives
-- in its own function: its locals are scoped there and the main chunk stays
-- small. Nothing outside needs them - the boot section below only touches S,
-- the farm helpers and RunService.
local function buildUI()

local T = {
    Farm   = Window:CreateTab({ Name = "Farm" }),
    Loot   = Window:CreateTab({ Name = "Loot" }),
    Gear   = Window:CreateTab({ Name = "Gear" }),
    Quest  = Window:CreateTab({ Name = "Quest" }),
    Combat = Window:CreateTab({ Name = "Combat" }),
    Char   = Window:CreateTab({ Name = "Character" }),
    Data   = Window:CreateTab({ Name = "Data" }),
    Auto   = Window:CreateTab({ Name = "Automation" }),
    Info   = Window:CreateTab({ Name = "Info" }),
    Mail   = Window:CreateTab({ Name = "Mail" }),
    Use    = Window:CreateTab({ Name = "Use" }),
    About  = Window:CreateTab({ Name = "About" }),
}
local function section(tab, title, open)
    return tab:CollapsingHeader({ Title = title, Open = open ~= false })
end

local function textLabel(parent, initial)
    local lbl = parent:Label({})
    local function set(text)
        pcall(function() lbl.Text = tostring(text) end)
    end
    set(initial or "")
    return lbl, set
end

S.ui = {}
local function chk(parent, key, cfg)
    local cb = cfg.Callback
    if cb then
        cfg.Callback = function(widget, v)
            if BUILDING then return end
            return cb(widget, v)
        end
    end
    local w = parent:Checkbox(cfg)
    S.ui[key] = w
    return w
end
local function cmb(parent, key, cfg)
    local cb = cfg.Callback
    if cb then
        cfg.Callback = function(widget, v)
            if BUILDING then return end
            return cb(widget, v)
        end
    end
    local w = parent:Combo(cfg)
    S.ui[key] = w
    return w
end
local function btn(parent, key, cfg)
    local cb = cfg.Callback
    cfg.Callback = function(...)
        if BUILDING then return end
        return cb(...)
    end
    local w = parent:Button(cfg)
    S.ui["btn_" .. key] = function() return cfg.Callback() end
    return w
end

------------------------------------------------------------------
-- TAB: FARM
------------------------------------------------------------------
T.Farm:Separator({ Text = "NSMW  ·  Cursed Blade" })
textLabel(T.Farm, "Ctrl+H  HUD      Ctrl+U  window      Ctrl+J  reset layout")

local f1 = section(T.Farm, "Master")
chk(f1, "farmOn", {
    Label = "Enable Farm",
    Value = S.farmOn,
    Callback = function(_, v)
        S.farmOn = v
        S.panic = false
        Farm.target = nil
        say(v and "farm on" or "farm off", v and "success" or "info")
    end,
})

chk(f1, "sleepMode", {
    Label = "SLEEP MODE (overnight)",
    Value = S.sleepMode,
    Callback = function(_, v)
        local on = S.setSleepMode and S.setSleepMode(v) or v
        say(on and "sleep mode ON — farm, map, pickup, equip, mail, quest, flee, sell common"
            or "sleep mode off", on and "success" or "info")
    end,
})
local _, setSleep = textLabel(f1, "-")
S.refreshSleep = function()
    pcall(function()
        setSleep(S.sleepMode
            and "ON · farm+map+pickup+equip+mail+quest+flee · sell all Common (equipped kept)"
            or "off — turn on before bed")
    end)
end
S.refreshSleep()

chk(f1, "autoMap", {
    Label = "Auto Enter Map (low-level farm)",
    Value = S.autoMap,
    Callback = function(_, v) S.autoMap = v end,
})

local mapItems = table.clone and table.clone(MAP_LABELS) or MAP_LABELS
cmb(f1, "mapId", {
    Label = "Farm map",
    Placeholder = tostring(S.mapId),
    Items = mapItems,
    Selected = (function()
        for _, row in ipairs(MAP_LIST) do
            if row[1] == S.mapId then return string.format("%d  %s", row[1], row[2]) end
        end
        return mapItems[1]
    end)(),
    NoAnimation = true,
    Callback = function(_, v)
        local id = tonumber(tostring(v):match("^(%d+)"))
        if id then
            S.mapId = id
            writeMapFile(id)
        end
    end,
})
btn(f1, "goMap", {
    Text = "Go to map  (lobby → load → respawn)",
    Callback = function()
        local id = tonumber(S.mapId) or 1001
        if S.requestMap(id) then
            say(string.format("map %d requested — this may teleport through the lobby", id), "info")
        else
            say("map request failed (no GameMgr yet?)", "error")
        end
    end,
})
local _, setMap = textLabel(f1, "-")
S.refreshMap = function()
    pcall(function()
        setMap(string.format("world %s   target map %d   autoMap %s",
            tostring(base("world")), tonumber(S.mapId) or 0,
            S.autoMap and "on" or "off"))
    end)
end
S.refreshMap()

cmb(f1, "targetMode", {
    Label = "Target",
    Placeholder = S.targetMode,
    Items = { "Nearest", "Lowest HP", "Highest HP", "Boss" },
    Selected = S.targetMode,
    NoAnimation = true,
    Callback = function(_, v)
        if type(v) ~= "string" then return end
        S.targetMode = v
        Farm.target = nil
    end,
})

cmb(f1, "minQuality", {
    Label = "Min Quality",
    Placeholder = S.minQuality,
    Items = { "All", "1+", "2+", "3+", "4 only" },
    Selected = S.minQuality,
    NoAnimation = true,
    Callback = function(_, v)
        if type(v) ~= "string" then return end
        S.minQuality = v
        Farm.target = nil
    end,
})

local f2 = section(T.Farm, "Timing")
cmb(f2, "castsPerTick", {
    Label = "Casts per tick",
    Placeholder = tostring(S.castsPerTick),
    Items = { "1", "2", "3", "4", "6", "8", "12" },
    Selected = tostring(S.castsPerTick),
    NoAnimation = true,
    Callback = function(_, v)
        S.castsPerTick = tonumber(v) or S.castsPerTick
    end,
})
cmb(f2, "burstEvery", {
    Label = "Burst interval (ms)",
    Placeholder = tostring(S.burstEvery),
    Items = { "0", "50", "80", "100", "150", "200", "300", "500" },
    Selected = tostring(S.burstEvery),
    NoAnimation = true,
    Callback = function(_, v)
        S.burstEvery = tonumber(v) or S.burstEvery
    end,
})
cmb(f2, "immuneMs", {
    Label = "Blacklist if no HP move (ms)",
    Placeholder = tostring(S.immuneMs),
    Items = { "0", "1000", "1500", "2500", "4000" },
    Selected = tostring(S.immuneMs),
    NoAnimation = true,
    Callback = function(_, v)
        S.immuneMs = tonumber(v) or S.immuneMs
    end,
})

local f3 = section(T.Farm, "Safety")
cmb(f3, "safeHp", {
    Label = "Stop casting below HP %",
    Placeholder = tostring(S.safeHp),
    Items = { "0", "15", "25", "30", "40", "50" },
    Selected = tostring(S.safeHp),
    NoAnimation = true,
    Callback = function(_, v)
        S.safeHp = tonumber(v) or S.safeHp
    end,
})
chk(f3, "extraSkills", {
    Label = "Also fire Q/F/R",
    Value = S.extraSkills,
    Callback = function(_, v) S.extraSkills = v end,
})
chk(f3, "autoRetarget", {
    Label = "Auto retarget on death / phase",
    Value = S.autoRetarget,
    Callback = function(_, v) S.autoRetarget = v end,
})

local f4 = section(T.Farm, "Actions", false)
btn(f4, "pick", {
    Text = "Pick Target Now",
    Callback = function()
        Farm.target = pickTarget()
        say(Farm.target and ("target " .. Farm.target.model.Name) or "no mob", "success")
    end,
})
btn(f4, "clear", {
    Text = "Clear Target",
    Callback = function()
        Farm.target = nil
        say("target cleared", "info")
    end,
})
btn(f4, "dump", {
    Text = "Print Entities",
    Callback = function()
        local folder = workspace:FindFirstChild("Entity")
        local n = 0
        for _, m in ipairs(folder and folder:GetChildren() or {}) do
            local t = buildTarget(m)
            if t then
                n += 1
                print(("[nsmw] %s hp=%.0f/%.0f q=%s")
                    :format(m.Name, t.hum.Health, t.hum.MaxHealth, tostring(t.quality)))
            end
        end
        say(n .. " entities", "success")
    end,
})

local f5 = section(T.Farm, "Live")
local _, setFarmLive = textLabel(f5, "-")
task.spawn(function()
    while S.gen == MYGEN do
        task.wait(0.4)
        pcall(function()
            local t = Farm.target
            setFarmLive(string.format(
                "farm %s   target %s\nhp %s   panic %s\n%d casts every %dms   blacklist after %dms",
                S.farmOn and "ON" or "off",
                t and t.model.Name or "-",
                t and string.format("%.0f/%.0f", t.hum.Health, t.hum.MaxHealth) or "-",
                tostring(S.panic == true),
                S.castsPerTick, S.burstEvery, S.immuneMs))
        end)
    end
end)

------------------------------------------------------------------
-- TAB: COMBAT
------------------------------------------------------------------
local c1 = section(T.Combat, "Damage Meter")
local _, setDmg = textLabel(c1, "-")
task.spawn(function()
    while S.gen == MYGEN do
        task.wait(0.3)
        pcall(function()
            local m = S.meter
            local p = getLP()
            local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
            setDmg(string.format(
                "dps %s   hits %d   total %s\npeak %s   taken %s\nplayer hp %s / %s",
                fmt0(m.dps), m.hits, fmt(m.dmg), fmt0(m.peak), fmt(m.taken),
                hum and string.format("%.0f", hum.Health) or "-",
                hum and string.format("%.0f", hum.MaxHealth) or "-"))
        end)
    end
end)
btn(c1, "resetMeter", {
    Text = "Reset Meter",
    Callback = function()
        S.meter = { hits = 0, dmg = 0, taken = 0, dps = 0, peak = 0 }
        Meter.window = {}
        Meter.lastHit = 0
        say("meter reset", "success")
    end,
})

local c2 = section(T.Combat, "How damage works", false)
textLabel(c2,
    "Per-hit damage is computed on the server from its own\n" ..
    "data. Raising cPlayer.atk or skill.atk does nothing.\n" ..
    "Measured: one cast per frame is accepted at about\n" ..
    "13 hits/s; bigger per-packet batches get dropped.")

------------------------------------------------------------------
-- TAB: CHARACTER
------------------------------------------------------------------
local STAT_ROWS = {
    { "exp", "exp" }, { "power", "power" }, { "agile", "agile" },
    { "wisdom", "wisdom" }, { "resetPoint", "reset" },
    { "world", "world" }, { "team", "team" },
}
local ch1 = section(T.Char, "Player Data")
local _, setChar = textLabel(ch1, "-")

local function statString()
    local out = {}
    for _, row in ipairs(STAT_ROWS) do
        local ok, v = pcall(function() return base(row[1]) end)
        out[#out + 1] = row[2] .. "=" .. (ok and tostring(v) or "?")
    end
    local bag = base("bag")
    local chars = base("characterDic")
    out[#out + 1] = "bag=" .. tostring(bag and bag.count or "?")
    out[#out + 1] = "chars=" .. tostring(chars and chars.count or "?")
    return table.concat(out, "   ")
end

local function refreshChar()
    setChar(statString())
end
refreshChar()
btn(ch1, "refreshChar", { Text = "Refresh", Callback = refreshChar })

------------------------------------------------------------------
-- TAB: CHARACTER · Power Progression
------------------------------------------------------------------
-- Attributes and talents are the only two things that raise per-hit damage and
-- survivability for free, and this account was sitting on 55 unspent talent
-- points with 3 talents active. This panel spends them and keeps spending as
-- levels come in.
local cp1 = section(T.Char, "Power Progression")
chk(cp1, "autoAttr", {
    Label = "Auto Attributes (spend all points)",
    Value = S.autoAttr,
    Callback = function(_, v) S.autoAttr = v end,
})
cmb(cp1, "attrSplit", {
    Label = "Point split",
    Placeholder = S.attrSplit,
    Items = { "All Power", "Power 2/3", "Power/Agile" },
    Selected = S.attrSplit,
    NoAnimation = true,
    Callback = function(_, v)
        if type(v) ~= "string" then return end
        S.attrSplit = v
    end,
})
local _, setAttr = textLabel(cp1, "-")
local function refreshAttr()
    local lv = playerLevel()
    local budget = attrBudget()
    local spent = attrSpent()
    local free = math.max(0, budget - spent)
    setAttr(string.format(
        "level %d   points %d/%d   free %d\npower %d  agile %d  wisdom %d\nnext level in %s   exp/min %s",
        lv, spent, budget, free,
        tonumber(base("power")) or 0,
        tonumber(base("agile")) or 0,
        tonumber(base("wisdom")) or 0,
        fmt(expToNext(tonumber(base("exp")) or 0)),
        fmt(S.rate.perMin or 0)))
end
refreshAttr()
btn(cp1, "spendAttr", {
    Text = "Spend Attribute Points",
    Callback = function()
        local n = S.spendAttributes()
        refreshAttr()
        say(n > 0 and (n .. " attribute points spent") or "nothing to spend", n > 0 and "success" or "info")
    end,
})

chk(cp1, "autoTalent", {
    Label = "Auto Talent (activate unlocked)",
    Value = S.autoTalent,
    Callback = function(_, v) S.autoTalent = v end,
})
local _, setTalent = textLabel(cp1, "-")
local function refreshTalent()
    local DM = getDataMgr()
    local active, avail, locked = 0, 0, 0
    if DM then
        local ok, t = pcall(function() return DM:GetTalent() end)
        if ok and type(t) == "table" then
            for _, tree in ipairs({ "power", "agile", "wisdom" }) do
                local tiers = t[tree]
                if type(tiers) == "table" then
                    for lvl = 1, 5 do
                        local tier = tiers[lvl]
                        if type(tier) == "table" then
                            for _, e in pairs(tier) do
                                local st = type(e) == "table" and e[2] or 1
                                if st == 3 then active += 1
                                elseif st == 2 then avail += 1
                                else locked += 1 end
                            end
                        end
                    end
                end
            end
        end
    end
    setTalent(string.format("active %d   available %d   locked %d\nlast %s",
        active, avail, locked, tostring(S.talentStat.last)))
end
refreshTalent()
btn(cp1, "spendTalent", {
    Text = "Activate Talents",
    Callback = function()
        local n = S.spendTalents()
        refreshTalent()
        say(n > 0 and (n .. " talents activated") or "no talent available", n > 0 and "success" or "info")
    end,
})

chk(cp1, "autoTaskRepop", {
    Label = "Keep quest mobs spawning",
    Value = S.autoTaskRepop,
    Callback = function(_, v) S.autoTaskRepop = v end,
})
cmb(cp1, "taskRepopEvery", {
    Label = "Re-arm interval",
    Placeholder = tostring(S.taskRepopEvery) .. "s",
    Items = { "10", "15", "20", "25", "30", "45", "60" },
    Selected = tostring(S.taskRepopEvery),
    NoAnimation = true,
    Callback = function(_, v)
        local n = tonumber(v)
        if n then S.taskRepopEvery = math.floor(n) end
    end,
})
local _, setRepop = textLabel(cp1, "-")
local function refreshRepop()
    setRepop(string.format("repops %d   every %ds\nlast task %s",
        S.taskStat.repops, S.taskRepopEvery, tostring(S.taskStat.last)))
end
refreshRepop()
btn(cp1, "repopNow", {
    Text = "Re-arm Task Now",
    Callback = function()
        local ok = S.repopTask()
        refreshRepop()
        say(ok and "task re-armed" or "no task to re-arm", ok and "success" or "warning")
    end,
})

------------------------------------------------------------------
-- TAB: DATA
------------------------------------------------------------------
local d1 = section(T.Data, "Config Modules")
cmb(d1, "configName", {
    Label = "Module",
    Placeholder = "WorldData",
    Items = CONFIGS,
    Selected = "WorldData",
    NoAnimation = true,
    Callback = function() end,
})
local _, setCfg = textLabel(d1, "pick a module and press Count")
btn(d1, "countCfg", {
    Text = "Count Entries",
    Callback = function()
        local picked = "WorldData"
        local w = S.ui.configName
        if w and w.Value and w.Value ~= "" then picked = w.Value end
        local n = countConfig(picked)
        setCfg(picked .. " = " .. tostring(n or "missing"))
        say(picked .. " = " .. tostring(n or "missing"), "success")
    end,
})

local d2 = section(T.Data, "Tasks")
local _, setTasks = textLabel(d2, "-")
btn(d2, "dumpTasks", {
    Text = "Dump Task IDs",
    Callback = function()
        local ids = taskIds()
        setTasks(ids)
        say(ids, "success")
    end,
})

local d3 = section(T.Data, "Managers", false)
btn(d3, "checkMgrs", {
    Text = "Check Managers",
    Callback = function()
        local names = { "DataMgr", "GameMgr", "NetMgr", "EventMgr", "InputMgr" }
        local out = {}
        for _, name in ipairs(names) do
            out[#out + 1] = name .. "=" .. tostring(getManager(name) and "ok" or "nil")
        end
        say(table.concat(out, "  "), "success")
    end,
})

------------------------------------------------------------------
-- TAB: AUTOMATION
------------------------------------------------------------------
local au1 = section(T.Auto, "Rewards")
textLabel(au1, "Calls the same GetReward the panels use.")
btn(au1, "claimAll", {
    Text = "Claim All",
    Callback = function()
        local n, sent, failed = S.claimAll()
        say(string.format("rewards %d sent [%s] fail [%s]", n, sent or "", failed or ""),
            n > 0 and "success" or "warning")
    end,
})
for _, kind in ipairs(REWARD_KINDS) do
    btn(au1, "claim_" .. kind, {
        Text = "Claim " .. kind,
        Callback = function()
            local ok, msg = S.claimReward(kind)
            say(msg, ok and "success" or "warning")
        end,
    })
end

local au2 = section(T.Auto, "World Tasks")
btn(au2, "nextTask", {
    Text = "Start Next Task",
    Callback = function()
        local ok, msg = S.startNextTask()
        say(msg, ok and "success" or "warning")
    end,
})
textLabel(au2,
    "StartNextTask reads GetWorldTask, picks a guid that is\n" ..
    "not already active, then StartWorldTask + TrackTask.")

------------------------------------------------------------------
-- TAB: MAIL
------------------------------------------------------------------
local m1 = section(T.Mail, "Mailbox")
chk(m1, "autoMail", {
    Label = "Enable auto-claim mail",
    Value = S.autoMail,
    Callback = function(_, v) S.autoMail = v end,
})
local _, setMail = textLabel(m1, "-")
local function refreshMail()
    local m = S.mail or {}
    setMail(string.format("claimed %d   last %s", tonumber(m.claimed) or 0, tostring(m.last or "-")))
end
refreshMail()
btn(m1, "claimMail", {
    Text = "Claim Mail Now",
    Callback = function()
        local sent, closed, gained, last = S.claimMail()
        refreshMail()
        say(last, (sent or 0) > 0 and "success" or "info")
    end,
})

------------------------------------------------------------------
-- TAB: USE
------------------------------------------------------------------
local u1 = section(T.Use, "Item Use")
chk(u1, "autoUse", {
    Label = "Enable auto-use item",
    Value = S.autoUse,
    Callback = function(_, v) S.autoUse = v end,
})
chk(u1, "useChest", {
    Label = "Use Chest",
    Value = S.useChest,
    Callback = function(_, v) S.useChest = v end,
})
chk(u1, "usePotion", {
    Label = "Use Potion",
    Value = S.usePotion,
    Callback = function(_, v) S.usePotion = v end,
})
cmb(u1, "useMaxPerTick", {
    Label = "Max use per tick",
    Placeholder = tostring(S.useMaxPerTick),
    Items = { "1", "2", "3", "5", "8", "10" },
    Selected = tostring(S.useMaxPerTick),
    NoAnimation = true,
    Callback = function(_, v) S.useMaxPerTick = tonumber(v) or S.useMaxPerTick end,
})
local _, setUse = textLabel(u1, "-")
local function refreshUse()
    local u = S.use or {}
    setUse(string.format("used %d   last %s", tonumber(u.total) or 0, tostring(u.last or "-")))
end
refreshUse()
btn(u1, "useNow", {
    Text = "Use Now",
    Callback = function()
        local n = S.useItemsOnce()
        refreshUse()
        say(string.format("used %d item", n), n > 0 and "success" or "info")
    end,
})

------------------------------------------------------------------
-- TAB: INFO
------------------------------------------------------------------
local i1 = section(T.Info, "Status")
local _, setInfo = textLabel(i1, "-")
task.spawn(function()
    while S.gen == MYGEN do
        task.wait(0.6)
        pcall(function()
            local me = getCP()
            local ent = workspace:FindFirstChild("Entity")
            local mobs = 0
            if ent then
                for _, m in ipairs(ent:GetChildren()) do
                    if buildTarget(m) then mobs += 1 end
                end
            end
            setInfo(string.format(
                "place %d   players %d   mobs %d\ncPlayer %s   skill101 %s\ntarget mode %s   min quality %s\nworld %s   team %s   exp %s",
                game.PlaceId,
                #Players:GetPlayers(),
                mobs,
                me and "ok" or "nil",
                (me and me.skillList and me.skillList[101] and me.skillList[101].skill) and "ok" or "nil",
                S.targetMode, S.minQuality,
                tostring(base("world")), tostring(base("team")), tostring(base("exp"))))
        end)
    end
end)
-- Quest chain state: which story step the account is on and what the hub is
-- doing about it. Story steps are the real gate on new maps, so this is the line
-- that tells you whether an overnight run is progressing or stuck.
local _, setChain = textLabel(i1, "-")
task.spawn(function()
    while S.gen == MYGEN do
        task.wait(1)
        pcall(function()
            local step = S.questType
            local kind = "?"
            if step == 1001 then kind = "kill (farm handles)"
            elseif step == 1002 then kind = "talk (auto-completes)"
            elseif step == 1003 then kind = "enter map (switches)" end
            setChain(string.format("quest %s   type %s\n%s\nchain %s   map target %s",
                tostring(S.questId or "-"), tostring(step or "-"), kind,
                tostring(S.quest.state or "-"), tostring(S.mapId)))
        end)
    end
end)
btn(i1, "rehook", {
    Text = "Re-hook (re-read cPlayer + managers)",
    Callback = function()
        CPmod = nil
        mgrCache = {}
        DataMgrCached = nil
        Farm.hookedMe = nil
        say("re-hooked " .. tostring(getCP() and "ok" or "nil"), "success")
    end,
})

------------------------------------------------------------------
-- TAB: ABOUT
------------------------------------------------------------------
UI.about(T.About, {
    game = "Cursed Blade",
    tagline = "Farm and combat hub for Cursed Blade [ALPHA].",
    build = "NSMW hub v1  |  loader build",
    what = {
        "Farm casts the game's own TrigerSkill at the selected mob hitbox.",
        "Combat meter reads live DPS, hits and damage taken from the player entity.",
        "Automation covers reward claims and world-task start/track through GameMgr.",
        "Character, data and bag views show live state.",
    },
    notes = {
        "Per-hit damage is server-side; no local multiplier.",
        "One cast per rendered frame sustains about 13 hits/s; batches drop extras.",
        "Quality-4 bosses go invulnerable around 35% HP and are skipped.",
        "No trade, gifting or other account-state changes.",
    },
    controls = "Ctrl+U  window    Ctrl+H  HUD    Ctrl+J  reset layout",
})

------------------------------------------------------------------
-- HUD
------------------------------------------------------------------
S.hudWindow = ImGui:CreateWindow({
    Title = "NSMW HUD",
    AutoSize = "Y",
    NoTitleBar = true,
    NoClose = true,
    NoCollapse = true,
    NoResize = true,
    TabsBar = false,
})
S.hudWindow.Window.Name = "NsmmHudWindow"

local hudTab = S.hudWindow:CreateTab({ Name = "hud", Visible = true })
local hudTitle = hudTab:Label({})
local hudBody = hudTab:Label({})

S.hudWindow:SetSize(UDim2.fromOffset(360, 145))
S.hudWindow:SetPosition(UDim2.fromOffset(16, 96))

S.hudWindow.SetOpen = function(self, open)
    if open then
        S.hudWindow:SetSize(UDim2.fromOffset(360, 145))
        pcall(function() S.hudWindow.Window.Content.Body.Visible = true end)
    end
    self.Open = true
    return self
end

local function setHudTitle(text) pcall(function() hudTitle.Text = tostring(text) end) end
local function setHudBody(text) pcall(function() hudBody.Text = tostring(text) end) end
setHudTitle("NSMW")

local HUD_COLORS = {
    Idle    = Color3.fromRGB(120, 220, 255),
    success = Color3.fromRGB(120, 240, 170),
    warning = Color3.fromRGB(255, 200, 110),
    error   = Color3.fromRGB(255, 120, 120),
    info    = Color3.fromRGB(150, 170, 255),
}

function S.setHudVisible(v)
    if S.syncingHud then return S.hudVisible end
    S.hudVisible = v and true or false
    if S.hudWindow then pcall(function() S.hudWindow:SetVisible(S.hudVisible) end) end
    if S.ui and S.ui.hud then
        S.syncingHud = true
        pcall(function() S.ui.hud:SetTicked(S.hudVisible) end)
        S.syncingHud = false
    end
    return S.hudVisible
end
function S.toggleHud() return S.setHudVisible(not S.hudVisible) end

function S.setWindowVisible(v)
    S.windowVisible = v and true or false
    local win = S.mainWindow
    if win then
        pcall(function()
            if S.windowVisible and not win.Open then win:SetOpen(true) end
            win:SetVisible(S.windowVisible)
        end)
    end
    return S.windowVisible
end
function S.toggleWindow() return S.setWindowVisible(not S.windowVisible) end

function S.resetLayout()
    local win = S.mainWindow
    if win then
        pcall(function()
            win:SetSize(UDim2.fromOffset(680, 560))
            local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
                or Vector2.new(1920, 1080)
            local w = math.min(680, vp.X - 40)
            local h = math.min(585, vp.Y - 40)
            local x = math.max(20, math.floor((vp.X - w) / 2))
            local y = math.max(20, math.floor((vp.Y - h) / 2))
            win:SetPosition(UDim2.fromOffset(x, y))
            win:SetOpen(true)
            win:SetVisible(true)
        end)
    end
    S.windowVisible = true
    if S.hudWindow then
        pcall(function()
            S.hudWindow:SetSize(UDim2.fromOffset(360, 145))
            S.hudWindow:SetPosition(UDim2.fromOffset(16, 96))
            S.hudWindow:SetVisible(true)
        end)
    end
    S.hudVisible = true
    if S.ui and S.ui.hud then pcall(function() S.ui.hud:SetTicked(true) end) end
    return true
end

S.flashToken = 0
S.flashHud = function(kind)
    local color = HUD_COLORS[kind] or HUD_COLORS.Idle
    S.flashToken = (S.flashToken or 0) + 1
    local token = S.flashToken
    setHudTitle("NSMW  ·  " .. tostring(kind or "info"))
    pcall(function() hudTitle.TextColor3 = color end)
    task.delay(1.1, function()
        if S.flashToken ~= token then return end
        setHudTitle("NSMW")
        pcall(function() hudTitle.TextColor3 = HUD_COLORS.Idle end)
    end)
end

S.hudLast = nil
local rateClock = 0
S.hudConn = RunService.Heartbeat:Connect(function()
    if S.gen ~= MYGEN or not S.hudVisible then return end
    local t = Farm.target
    local p = getLP()
    local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
    -- Rate sampling is cheap but pointless every frame; once every 3s is plenty.
    local now = os.clock()
    if now - rateClock > 3 then
        rateClock = now
        pcall(sampleRate)
    end
    -- playerLevel() is now a local curve lookup, so call it every frame rather
    -- than caching: a cached value left the HUD stuck on an old level for a long
    -- time after a level-up.
    local lv = playerLevel()
    local expNow = tonumber(base("exp")) or 0
    local need = expToNext(expNow)
    local perMin = tonumber(S.rate.perMin) or 0
    -- Time to the next level at the current sustained rate. Without it there is no
    -- way to tell from the HUD whether an overnight run is on track or wasting the
    -- night on a map that pays nothing.
    local eta = "-"
    if need > 0 and perMin > 1000 then
        local mins = need / perMin
        if mins < 60 then
            eta = string.format("%.0fm", mins)
        elseif mins < 6000 then
            eta = string.format("%.1fh", mins / 60)
        else
            eta = string.format("%.1fd", mins / 1440)
        end
    end
    local lines = {
        (S.farmOn and "FARM ON" or "FARM off") .. (S.panic and "   PANIC" or ""),
        "target " .. (t and t.model.Name or "-")
            .. (t and string.format("  %.0f/%.0f", t.hum.Health, t.hum.MaxHealth) or ""),
        "dps " .. fmt0(S.meter.dps) .. "   hits " .. tostring(S.meter.hits),
        "hp " .. (hum and string.format("%.0f/%.0f", hum.Health, hum.MaxHealth) or "-")
            .. "   world " .. tostring(base("world")),
        string.format("lv %d   exp/min %s", lv, fmt(perMin)),
        string.format("next %s (%s)   pts %d",
            fmt(need), eta,
            math.max(0, attrBudget() - attrSpent())),
    }
    local text = table.concat(lines, "\n")
    if text ~= S.hudLast then
        S.hudLast = text
        setHudBody(text)
    end
end)

S.setHudVisible(S.hudVisible)

-- HUD checkbox lives on the Farm tab, next to the master switch.
local f6 = section(T.Farm, "Interface", false)
chk(f6, "hud", {
    Label = "Show HUD",
    Value = S.hudVisible,
    Callback = function(_, v)
        if S.setHudVisible then S.setHudVisible(v) end
    end,
})
btn(f6, "hudToggle", {
    Text = "Toggle HUD",
    Callback = function()
        local on2 = S.toggleHud()
        say("HUD " .. (on2 and "shown" or "hidden"), "success")
    end,
})
btn(f6, "windowToggle", {
    Text = "Toggle Window",
    Callback = function()
        local on2 = S.toggleWindow()
        say("window " .. (on2 and "shown" or "hidden"), "success")
    end,
})
btn(f6, "resetLayout", {
    Text = "Reset Layout",
    Callback = function()
        S.resetLayout()
        say("layout reset", "success")
    end,
})

------------------------------------------------------------------
-- GLOBAL KEYS
------------------------------------------------------------------
S.keyConn = UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    local needCtrl = S.hudNeedsCtrl ~= false
    local held = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
        or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
    if needCtrl and not held then return end

    if input.KeyCode == S.hudKey then
        S.toggleHud()
    elseif input.KeyCode == S.windowKey then
        S.toggleWindow()
    elseif input.KeyCode == S.layoutKey then
        S.resetLayout()
    end
end)

------------------------------------------------------------------
------------------------------------------------------------------
-- LOOT / FLEE / QUEST / SELL
------------------------------------------------------------------
local EventMgr = getManager("EventMgr")
local NetMgr   = getManager("NetMgr")
local GameMgr  = getManager("GameMgr")

S.autoPickup     = S.autoPickup ~= false   -- on by default
S.pickMinQuality = S.pickMinQuality or "Common +"
S.pickStones     = S.pickStones ~= false
S.autoFlee       = S.autoFlee == true
S.fleeHp         = tonumber(S.fleeHp) or 35
S.fleeRecover    = tonumber(S.fleeRecover) or 55
S.fleeUntil      = tonumber(S.fleeUntil) or 0
S.autoQuest      = S.autoQuest == true
S.maxActiveTasks = tonumber(S.maxActiveTasks) or 1
S.autoSell       = false   -- always off on (re)load: it can sell the wrong item
S.sellMaxQuality = S.sellMaxQuality or "Common"
S.sellSkipType   = S.sellSkipType or "Weapon"
S.sellMode       = S.sellMode or "Sell"
S.sellKeepStones = S.sellKeepStones ~= false

S.autoEquip      = S.autoEquip ~= false   -- on by default, only swaps to better gear
S.equipMinGain   = tonumber(S.equipMinGain) or 0
-- -1 means "never": a slot you equipped by hand is left alone until you
-- release it. Older builds defaulted to 50 (% better), which still let the
-- auto loop replace a hand-picked item with a strong drop - that is what made
-- a manual sword change look like it "snapped back".
if not S.manualV2 then S.equipManualGain = -1; S.manualV2 = true end
S.equipManualGain = tonumber(S.equipManualGain) or -1
S.respectManual  = S.respectManual ~= false   -- on: a sword you equip by hand is not replaced for a tiny gain
S.equipSlots     = S.equipSlots or "All"
S.equipBasis     = S.equipBasis or "Combat stats"

S.reinforce      = false   -- always off on (re)load: it spends stones
S.reinforceCap   = tonumber(S.reinforceCap) or 0
S.reinforcePerTick = tonumber(S.reinforcePerTick) or 3
S.reinforceSlots = S.reinforceSlots or "All"
S.forge          = S.forge or { total = 0, gain = 0, last = "-" }

S.discard        = false   -- always off on (re)load: it destroys items
S.discardReserve = tonumber(S.discardReserve) or 3
S.discardStat    = S.discardStat or { total = 0, last = "-" }

S.furnace        = false   -- always off on (re)load: it spends coin + stones
S.furnaceRecipe  = tonumber(S.furnaceRecipe) or 0
S.furnacePerTick = tonumber(S.furnacePerTick) or 1
S.furnaceCoinFloor = tonumber(S.furnaceCoinFloor) or 0
S.furnaceStonesOnly = S.furnaceStonesOnly ~= false
S.furnaceSurplus = tonumber(S.furnaceSurplus) or 10
S.furnaceStat    = S.furnaceStat or { attempts = 0, wins = 0, coin = 0, last = "-" }

S.autoMail       = S.autoMail ~= false   -- on by default, claiming mail is free loot
S.autoUse        = S.autoUse == true

-- PROGRESSION (safe, permanent power): attribute points and talents are the two
-- biggest power levers an account has, and both are free. Nothing here spends
-- anything that can be lost, so both default ON. (State itself is initialised
-- near the top of the file, before the Character tab is built.)
S.useChest       = S.useChest ~= false
S.usePotion      = S.usePotion ~= false
S.useMaxPerTick  = tonumber(S.useMaxPerTick) or 5
S.mail = S.mail or {}
S.mail.claimed = tonumber(S.mail.claimed) or 0
S.mail.last    = S.mail.last or "-"
S.use = S.use or {}
S.use.total = tonumber(S.use.total) or 0
S.use.last  = S.use.last or "-"

S.loot = S.loot or {}
S.loot.picked  = tonumber(S.loot.picked) or 0
S.loot.skipped = tonumber(S.loot.skipped) or 0
S.loot.stones  = tonumber(S.loot.stones) or 0
S.loot.last    = S.loot.last or "-"

S.quest = S.quest or {}
S.quest.state = S.quest.state or "-"

S.sell = S.sell or {}
S.sell.sold = tonumber(S.sell.sold) or 0
S.sell.last = S.sell.last or "-"
S.sell.coin = tonumber(S.sell.coin) or 0
if S.sellVersion ~= 3 then S.sell.sold = 0; S.sell.coin = 0; S.sellVersion = 3 end

S.gear = S.gear or {}
S.gear.equipped = tonumber(S.gear.equipped) or 0
S.gear.last     = S.gear.last or "-"
S.gear.best     = S.gear.best or {}
S.gear.hold     = S.gear.hold or {}   -- slot -> uid the player equipped by hand

local QRANK = { common = 1, elite = 2, epic = 3, legend = 4, myth = 5, devil = 6 }
local PICK_ITEMS = { "All", "Common +", "Elite +", "Epic +", "Legend +", "Myth +" }
local PICK_MIN = { ["All"] = 0, ["Common +"] = 1, ["Elite +"] = 2, ["Epic +"] = 3, ["Legend +"] = 4, ["Myth +"] = 5 }
local SELL_MAX = { ["Common"] = 1, ["Elite"] = 2, ["Epic"] = 3, ["Legend"] = 4, ["Myth"] = 5 }

local function qrank(q)
    return QRANK[tostring(q)] or 1
end

------------------------------------------------------------------
-- SLEEP MODE (overnight preset, persisted across reload/rejoin)
------------------------------------------------------------------
local function writeSleepFile()
    if type(writefile) ~= "function" then return false end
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
    return pcall(writefile, SLEEP_FILE, table.concat(lines, "\n"))
end

local function applySleepPreset()
    S.farmOn = true
    S.autoMap = true
    -- Farm the highest story map this character can enter rather than idling in
    -- the level-1 zone: enemy strength scales with level, so the payout scales too.
    if (tonumber(S.mapId) or 1001) < 1002 then S.mapId = 1002 end
    S.autoPickup = true
    S.pickStones = true
    S.autoEquip = true
    S.autoMail = true
    S.autoQuest = true
    S.autoFlee = true
    S.autoSell = true
    -- Overnight the bag fills with elite/epic/legend drops that are all worse than
    -- what is worn. A quality threshold can never clear that, so sleep mode sells
    -- by comparison instead: anything not an upgrade over the worn slot goes.
    S.sellMode = "Upgrade Only"
    S.sellMaxQuality = "Common"
    S.sellSkipType = "None"   -- common swords/armor too; equipped + stones + potions stay
    S.sellKeepStones = true
    S.safeHp = 40
    S.fleeHp = 40
    S.fleeRecover = 60
    S.reinforce = false
    S.furnace = false
    S.discard = false
    S.autoUse = false
    -- Progression: free permanent power, so it is part of the overnight set.
    S.autoAttr = true
    S.autoTalent = true
    S.autoTaskRepop = true
end

local function restoreSafeSpot()
    if type(SLEEP_SAVED) ~= "table" then return end
    local sx = tonumber(SLEEP_SAVED.safeX)
    local sy = tonumber(SLEEP_SAVED.safeY)
    local sz = tonumber(SLEEP_SAVED.safeZ)
    local sw = tonumber(SLEEP_SAVED.safeWorld)
    -- A spot saved on another map is worse than no spot: it would teleport the
    -- character to coordinates that do not exist on the current map. Only restore
    -- it when the saved world matches (or the file predates the field).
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
    pcall(function() if S.refreshSleep then S.refreshSleep() end end)
    pcall(function() if S.flashHud then S.flashHud(S.sleepMode and "success" or "info") end end)
    return S.sleepMode
end

S.saveSleepProfile = function() return writeSleepFile() end

if S.sleepMode then
    applySleepPreset()
    restoreSafeSpot()
end

-- (itemConfig lives near the top: see the configAsync note about GetConfig
-- yielding forever, which is why it is not a direct call.)

-- ItemData entries carry the *base* (common) template: attribute.count is 1 but
-- the values live behind the metatable, so a plain pairs() sees an empty table
-- and every armour piece scores 0. Reading the table through __index / tostring
-- is unreliable, so armour worth is taken from `price` scaled by quality. That
-- ordering matches what the game shows in the bag, and it is what makes a
-- legend drop clearly better than an elite one of the same id.
local function priceOf(cfg)
    if type(cfg) ~= "table" then return 0 end
    return tonumber(cfg.price) or 0
end

-- Stones are the enchant currency: every variant (Fort / Enhance / Enchant /
-- Reforge / Extract / Divine / Reroll ...) is script="Metal" and named *Stone.
-- They are always worth picking up regardless of the quality filter.
local function isStone(cfg, name)
    if type(cfg) == "table" then
        if tostring(cfg.script) == "Metal" then return true end
        local n = tostring(cfg.name or "")
        if n:lower():find("stone", 1, true) then return true end
    end
    if name and tostring(name):lower():find("stone", 1, true) then return true end
    return false
end

local function playerHum()
    local p = getLP()
    local c = p and p.Character
    if not c then return nil, nil end
    return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart")
end

-- A drop that passes the filter is picked up through the game's own PickUp().
if S.dropConn then pcall(function() S.dropConn:Disconnect() end) end
if EventMgr then
    S.dropConn = EventMgr:AddEvent("DropItem", function(drop)
        if S.gen ~= MYGEN or not S.autoPickup then return end
        local it = (type(drop) == "table" and drop.item) or nil
        local cfg = (type(drop) == "table" and drop.data) or nil
        local q = (type(it) == "table" and it.quality) or (type(cfg) == "table" and cfg.quality) or "common"
        local name = (type(cfg) == "table" and cfg.name) or tostring(q)
        local stone = S.pickStones and isStone(cfg, name)
        if not stone and qrank(q) < (PICK_MIN[S.pickMinQuality] or 0) then
            S.loot.skipped += 1
            S.loot.last = "skip " .. tostring(name) .. " (" .. tostring(q) .. ")"
            return
        end
        local ok = pcall(function() drop:PickUp() end)
        if ok then
            S.loot.picked += 1
            if stone then S.loot.stones += 1 end
            S.loot.last = tostring(name) .. " (" .. tostring(q) .. ")"
            if S.flashHud then pcall(S.flashHud, "success") end
        else
            S.loot.last = "fail " .. tostring(name)
        end
    end)
end

-- Task finished -> claim the reward right away.
if S.taskConn then pcall(function() S.taskConn:Disconnect() end) end
if EventMgr then
    S.taskConn = EventMgr:AddEvent("TaskFinish", function(guid)
        if S.gen ~= MYGEN or guid == nil then return end
        if GameMgr then
            pcall(function() GameMgr:ReciveTaskReward(guid) end)
            S.quest.state = "claimed " .. tostring(guid)
        end
    end)
end

local function taskInfoMap()
    if not GameMgr then return nil end
    local ok, m = pcall(function() return GameMgr:GetTaskInfo() end)
    if ok and type(m) == "table" then return m end
    return nil
end

local function claimFinished()
    local m = taskInfoMap()
    if not m then return 0 end
    local n = 0
    for guid, info in pairs(m) do
        local done = false
        pcall(function() done = info:IsFinish() == true end)
        if done and info and not info.claim then
            pcall(function() GameMgr:ReciveTaskReward(guid) end)
            n += 1
        end
    end
    return n
end

local function startNext()
    if not GameMgr or not NetMgr then return nil end
    local ok, list = pcall(function() return NetMgr:InvokeServer("GetWorldTask") end)
    if not ok or type(list) ~= "table" then return nil end
    local active = taskInfoMap() or {}
    local guids = {}
    for guid in pairs(list) do guids[#guids + 1] = guid end
    table.sort(guids)
    for _, guid in ipairs(guids) do
        if active[guid] == nil then
            local ok1 = pcall(function() GameMgr:StartWorldTask(guid) end)
            pcall(function() GameMgr:TrackTask(guid) end)
            if ok1 then return guid end
        end
    end
    return nil
end

-- The story only advances when the CURRENT task is finished, and there are three
-- shapes of task in this game:
--
--   1001  kill N of mob X       -> the farm does this by itself
--   1002  talk to an NPC        -> the dialogue module is client-authoritative:
--                                  DialogueData.<npc> calls AddTaskValue(guid,1,i)
--                                  from the client and the server accepts it. No
--                                  NPC walk-up and no lobby trip needed.
--   1003  enter a map           -> server-checked. The only way is to actually
--                                  load that map, so the chain has to switch.
--
-- Without this the account stops dead on the first "talk to the Blacksmith"
-- step, which is exactly where it had been sitting. The map switch is the slow
-- part (lobby round trip), so it is attempted once per task guid.
S.questChain = function()
    local DM = getDataMgr()
    local GM = getManager("GameMgr")
    if not DM or not GM then return nil end
    local ok, tl = pcall(function() return DM:GetPlayerBaseData("taskList") end)
    if not ok or type(tl) ~= "table" then return nil end
    local arr = tl._array or tl
    local guid, id, done, claimed
    for _, v in pairs(arr) do
        if type(v) == "table" and v.track then
            guid, id, done, claimed = v.guid, v.id, v.isFinish, v.claim
            break
        end
    end
    if not guid then return nil end
    -- Per-task state is keyed by guid and must not leak across steps: a stale
    -- "already talked / already visited" flag on a NEW task guid would make the
    -- chain skip that step entirely.
    if S.questGuid ~= guid then
        S.questGuid = guid
        S.questReturnAt = nil
        S.questReturnMap = nil
        S.questReturned = nil
        S.questTalked = {}
        S.questMapTried = {}
    end
    if done then
        if not claimed then pcall(function() GM:ReciveTaskReward(guid) end) end
        return "claim"
    end
    local cfg = configAsync("TaskData", id)
    if type(cfg) ~= "table" then return nil end
    local ttype = tonumber(cfg.taskType)
    S.questType = ttype
    S.questId = id

    local prog = cfg.progress
    local entries = (type(prog) == "table" and (prog._array or prog)) or {}

    if ttype == 1002 then
        -- Talk task: replay exactly what the dialogue module does. One send per
        -- progress index, and never twice for the same guid (the server would
        -- simply ignore the extra, but it would spam the log all night).
        S.questTalked = S.questTalked or {}
        local mark = S.questTalked[guid]
        local now = os.clock()
        -- Retry with backoff: a talk step fired while the task list is still
        -- settling is silently dropped by the server, and with a permanent
        -- "done" flag the chain would then sit on that step for the whole night.
        if mark and now - mark < 45 then return "talk-wait" end
        S.questTalked[guid] = now
        local n = tonumber(prog.count) or #entries
        for i = 1, math.max(1, n) do
            pcall(function() GM:AddTaskValue(guid, 1, i) end)
            task.wait(0.3)
        end
        say("quest " .. tostring(id) .. ": talked (auto)", "success")
        return "talk"
    end

    if ttype == 1003 then
        -- Enter-map task: the target map id is the first field of the progress
        -- entry. Only fire when we are actually somewhere else.
        local entry = entries[1]
        local target = type(entry) == "table" and tonumber(entry[1]) or nil
        if not target then return nil end
        S.questMapTried = S.questMapTried or {}
        if tonumber(base("world")) == target then
            -- Standing on the quest map is not the same as finishing the step:
            -- the server only advances it on the world-change packet. Give it a
            -- moment, then go back to the farming map so the night is not spent
            -- on a map that pays less.
            if S.questReturned == guid then return "map-here" end
            if not S.questReturnAt then
                S.questReturnAt = os.clock() + 25
                S.questReturnMap = S.questMapTried[guid] or 1005
            end
            if os.clock() > S.questReturnAt then
                local back = tonumber(S.questReturnMap) or 1005
                S.questReturnAt = nil
                S.questReturnMap = nil
                S.questReturned = guid   -- never bounce back to the quest map again
                if tonumber(base("world")) ~= back then
                    S.requestMap(back)
                    say("quest map done — back to " .. tostring(back), "info")
                    return "map-return"
                end
            end
            return "map-here"
        end
        if S.questMapTried[guid] then return "map-wait" end
        S.questMapTried[guid] = tonumber(S.mapId) or 1005
        S.autoMap = true
        S.requestMap(target)
        say(string.format("quest %s: entering map %d", tostring(id), target), "info")
        return "map"
    end

    -- 1001 kill task: nothing to do, the farm is already killing on this map.
    return "kill"
end

-- Auto flee: teleport to the saved safe spot while HP is below the threshold.
local function autoFleeTick()
    if not S.autoFlee then return end
    local hum, hrp = playerHum()
    if not hum or not hrp or hum.Health <= 0 then return end
    -- The saved spot belongs to ONE map. Reusing it after a map change teleports
    -- the character to coordinates in the old map (which on a different map is
    -- either mid-air, inside geometry, or far outside the spawn area). Record a
    -- fresh spot whenever the world differs from the one it was captured on.
    local world = tonumber(base("world"))
    if S.safePos and S.safePos.world and world and S.safePos.world ~= world then
        S.safePos = nil
    end
    if S.sleepMode and not S.safePos then
        local p = hrp.Position
        S.safePos = { x = p.X, y = p.Y, z = p.Z, world = world }
        if S.saveSleepProfile then pcall(S.saveSleepProfile) end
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
-- buildUI's locals are invisible to the boot heartbeat, so publish the ones the
-- boot loop needs. Without this auto-flee silently never ran.
S.autoFleeTick = autoFleeTick

local function bagUidSet()
    local set = {}
    local b = base("bag")
    if type(b) == "table" and b.count then
        for i = 1, b.count do
            local it = b[i]
            if type(it) == "table" and it.uid then set[it.uid] = true end
        end
    end
    return set, b
end

-- Forward declaration: the real scoring function is defined in the GEAR section
-- below. sellJunkOnce needs it for "worse than equipped" mode, so the body is
-- bound later with a plain assignment. SLOT_OF_TYPE and equippedSlots are
-- declared here for the same reason: Lua only sees a local after its
-- declaration line, so a function defined above them would capture nil.
local gearWorth
local SLOT_OF_TYPE = {
    Weapon  = "main",
    Helmet  = "helmet",
    Cuirass = "cuirass",
    Glove   = "glove",
    Boots   = "boots",
}

local function equippedSlots()
    local eq = base("equipData")
    local m = {}
    if type(eq) == "table" and type(eq._array) == "table" then
        for slot, it in pairs(eq._array) do
            if type(it) == "table" then m[tostring(slot)] = it end
        end
    end
    return m
end

-- The game sells through GameMgr:SellAllItem(listOfBagIndexes) -- that is what
-- SellPanel's "Sell" button calls. Verified live: items leave the bag and coin
-- goes up. SellItem(uid, ...) is a dead end (server ignores it), so it is unused.
local function sellJunkOnce()
    if not GameMgr then return 0, 0, 0, 0 end
    local b0 = base("bag")
    if type(b0) ~= "table" or not b0.count then return 0, 0, 0, 0 end
    local maxRank = SELL_MAX[S.sellMaxQuality] or 1
    local skip = (S.sellSkipType ~= "None") and S.sellSkipType or nil
    local eq = base("equipData")
    local eqUid = {}
    if type(eq) == "table" and type(eq._array) == "table" then
        for _, it in pairs(eq._array) do
            if type(it) == "table" and it.uid then eqUid[it.uid] = true end
        end
    end
    local idxs, uids = {}, {}
    -- "Upgrade Only": keep exactly the single best candidate per slot (so a real
    -- upgrade is never sold), sell every other equipment piece regardless of
    -- quality. A 150/150 bag of elite/epic/legend drops that are all worse than
    -- the worn legend set is the normal state after an hour of farming, and no
    -- quality threshold can ever clear it.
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
                local slot = cfg and SLOT_OF_TYPE[tostring(cfg.type)]
                if slot then
                    local w = gearWorth(it)
                    local cur = bestBag[slot]
                    if not cur or w > cur.w then bestBag[slot] = { i = i, uid = it.uid, w = w } end
                end
            end
        end
    end
    local keepUid = {}
    if keepWorn then
        for slot, entry in pairs(bestBag) do
            -- only keep the best bag copy when it actually beats what is worn
            if entry.w > (wornScore[slot] or 0) * 1.001 then keepUid[entry.uid] = true end
        end
    end
    for i = b0.count, 1, -1 do
        local it = b0[i]
        if type(it) == "table" and it.uid and it.id and not eqUid[it.uid] then
            local cfg = itemConfig(it.id)
            local q = it.quality or (cfg and cfg.quality) or "common"
            local itemType = cfg and tostring(cfg.type) or ""
            local sellable = not (cfg and cfg.sell == false)
            local skipIt = skip and itemType:find(skip, 1, true) ~= nil
            local keepStone = S.sellKeepStones and isStone(cfg, cfg and cfg.name)
            local useAble = cfg and cfg.use == true
            local keepUse = useAble or itemType == "Chest"
            local passQuality = qrank(q) <= maxRank
            local passMode = keepWorn and not keepUid[it.uid] or passQuality
            if sellable and not skipIt and not keepStone and not keepUse and passMode then
                idxs[#idxs + 1] = i
                uids[#uids + 1] = it.uid
            end
        end
    end
    if #idxs == 0 then
        S.sell.last = "nothing to sell"
        return 0, b0.count, 0, 0
    end
    local c0 = tonumber(base("coin")) or 0
    local ok = pcall(function() GameMgr:SellAllItem(idxs) end)
    task.wait(0.6)
    local set1, b1 = bagUidSet()
    local removed = 0
    for _, uid in ipairs(uids) do
        if not set1[uid] then removed += 1 end
    end
    local c1 = tonumber(base("coin")) or 0
    local gain = math.max(0, c1 - c0)
    S.sell.sold += removed
    S.sell.coin += gain
    S.sell.last = string.format("%s %d/%d  +%s coin  bag %d",
        ok and "sold" or "send failed", removed, #idxs, fmt(gain), (b1 and b1.count) or -1)
    return removed, (b1 and b1.count) or -1, #idxs, gain
end

------------------------------------------------------------------
-- GEAR: the game's own power score + real equip call
------------------------------------------------------------------
local equipScoreFn
local function gameScore(it)
    if type(it) ~= "table" or not it.id then return 0 end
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
        if ok and type(v) == "number" then return v end
    end
    local cfg = itemConfig(it.id)
    if not cfg then return 0 end
    local qm = 1 + (qrank(it.quality or cfg.quality) - 1) * 0.25
    return (tonumber(cfg.price) or 0) * (tonumber(it.level) or 1) * 0.1
        * (1 + (tonumber(it.reinforce) or 0) / 100) * qm
end

-- Combat power, not market value: what actually hits harder / tanks more.
--   Weapon : atk * rof (damage per second) with crit weighting
--   Armour : sum of attribute values (def and friends)
local function statScore(it, cfg)
    cfg = cfg or itemConfig(it and it.id)
    if not cfg then return 0 end
    local rf = 1 + (tonumber(it.reinforce) or 0) / 100
    -- Quality is the single biggest multiplier on a drop and the game's own
    -- score weights it too. Without it every copy of an item id scores the same
    -- and nothing in a full bag ever looks worse than the worn piece.
    local qm = 1 + (qrank(it.quality or cfg.quality) - 1) * 0.35
    if tostring(cfg.type) == "Weapon" then
        local atk = tonumber(cfg.atk) or 0
        local rof = tonumber(cfg.rof) or 1
        local crit = tonumber(cfg.critical) or 0
        local rng = tonumber(cfg.range) or 6
        -- dps weighted slightly by range (a bow can hit from further away)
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
    if S.equipBasis == "Game value" then return gameScore(it) end
    return statScore(it, itemConfig(it and it.id)) * 10
end

-- Bound after equipScore exists: sellJunkOnce above only needs the name.
gearWorth = function(it)
    if type(it) ~= "table" or not it.id then return 0 end
    local ok, v = pcall(equipScore, it)
    if ok and type(v) == "number" then return v end
    return 0
end

local function bagIndexByUid(uid)
    local b = base("bag")
    if type(b) ~= "table" or not b.count then return nil end
    for i = 1, b.count do
        local it = b[i]
        if type(it) == "table" and it.uid == uid then return i end
    end
    return nil
end

local function statLine(it, cfg)
    if not cfg then return "-" end
    local bits = { tostring(cfg.name) .. " [" .. tostring(cfg.quality) .. "]" }
    if tostring(cfg.type) == "Weapon" then
        bits[#bits + 1] = string.format("atk %s  rof %s  crit %s  rng %s",
            tostring(cfg.atk), tostring(cfg.rof), tostring(cfg.critical), tostring(cfg.range))
    elseif type(cfg.attribute) == "table" and cfg.attribute._array then
        local a = {}
        for k, v in pairs(cfg.attribute._array) do a[#a + 1] = tostring(k) .. " " .. tostring(v) end
        if #a > 0 then bits[#bits + 1] = table.concat(a, "  ") end
    end
    bits[#bits + 1] = string.format("lv %s  rf %s%%  score %.0f",
        tostring(it.level), tostring(it.reinforce or 0), equipScore(it))
    local desc = tostring(cfg.introduce or ""):gsub("<[^>]->", "")
    if desc ~= "" then bits[#bits + 1] = desc end
    return table.concat(bits, "  |  ")
end

-- Equip by uid, verified. EquipEquipment takes a BAG INDEX, and the bag shifts
-- constantly while farming (loot pickup/sell), so an index resolved a moment ago
-- can point at a different item by the time the server applies it. That is how
-- a swap could land on the wrong weapon. Retry with a fresh index and confirm
-- the slot really holds the wanted uid.
local function equipByUid(slot, uid, tries)
    if not GameMgr or not uid then return false, "no uid" end
    tries = tries or 3
    for attempt = 1, tries do
        local idx = bagIndexByUid(uid)
        if not idx then return false, "not in bag" end
        pcall(function() GameMgr:EquipEquipment(idx) end)
        task.wait(0.12)
        local now = equippedSlots()[slot]
        if now and tostring(now.uid) == tostring(uid) then return true, "ok" end
        if attempt < tries then task.wait(0.15) end
    end
    return false, "bag shifted"
end

-- Returns: number equipped this pass, human readable summary, per-slot preview
local function equipBestOnce(apply)
    if not GameMgr then return 0, "no GameMgr", {} end
    local b = base("bag")
    if type(b) ~= "table" or not b.count then return 0, "empty bag", {} end
    local eq = equippedSlots()
    local eqUid = {}
    for _, it in pairs(eq) do if it.uid then eqUid[it.uid] = true end end

    -- Manual pick protection.
    --
    -- `S.gear.ours[slot]` is the uid THIS hub last equipped in that slot (nil
    -- when the hub has never equipped that slot). Anything else that is worn
    -- was put there by the player, so it is a manual pick and is only replaced
    -- when a bag item is better by `equipManualGain` percent. Using the hub's
    -- own record instead of diffing ticks matters: the auto loop runs every 5s
    -- and would overwrite a plain "changed since last tick" snapshot before it
    -- could ever be seen.
    S.gear.hold = S.gear.hold or {}
    S.gear.ours = S.gear.ours or {}
    if next(S.gear.ours) == nil then
        -- first run after a fresh inject: accept whatever is already worn
        for slot, it in pairs(eq) do
            if it and it.uid then S.gear.ours[slot] = it.uid end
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
    for i = 1, b.count do
        local it = b[i]
        if type(it) == "table" and it.uid and it.id and not eqUid[it.uid] then
            local cfg = itemConfig(it.id)
            local slot = cfg and SLOT_OF_TYPE[tostring(cfg.type)]
            if slot then
                local sc = equipScore(it)
                local cur = best[slot]
                if not cur or sc > cur.score then
                    best[slot] = {
                        score = sc, uid = it.uid, id = it.id, name = tostring(cfg.name),
                        q = tostring(it.quality or cfg.quality), cfg = cfg, item = it,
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
    local order = { "main", "helmet", "cuirass", "glove", "boots" }
    for _, slot in ipairs(order) do
        local cand = best[slot]
        if cand then
            local cur = eq[slot]
            local curScore = cur and equipScore(cur) or 0
            local mul = (S.respectManual and S.gear.hold[slot] and cur and cur.uid == S.gear.hold[slot])
                and math.max(minMul, manualMul) or minMul
            preview[slot] = {
                best = cand, cur = cur, curScore = curScore,
                better = cand.score > curScore * mul,
            }
            if cand.score > curScore * mul then
                if apply then
                    local ok, why = equipByUid(slot, cand.uid)
                    if ok then
                        changed += 1
                        lines[#lines + 1] = string.format("%s -> %s (%.0f > %.0f)",
                            slot, cand.name, cand.score, curScore)
                        eq[slot] = cand.item
                        S.gear.ours[slot] = cand.uid
                        S.gear.hold[slot] = nil
                    else
                        lines[#lines + 1] = string.format("%s: %s skipped (%s)",
                            slot, cand.name, why)
                    end
                else
                    lines[#lines + 1] = string.format("%s: %s (%.0f -> %.0f)",
                        slot, cand.name, curScore, cand.score)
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

-- Forget manual picks: whatever is worn right now becomes "ours", so the auto
-- loop is free to replace it again. Needed because simply clearing `hold` does
-- nothing - the next pass re-flags the slot as manual (ours ~= worn uid).
function S.releaseHolds()
    local eq = equippedSlots()
    S.gear.hold = {}
    S.gear.ours = S.gear.ours or {}
    for slot, it in pairs(eq) do
        if it and it.uid then S.gear.ours[slot] = it.uid end
    end
    return true
end

------------------------------------------------------------------
-- REINFORCE: forge one equipped item with one stone
--
-- The Forge button in ForgePanel calls exactly this:
--     GameMgr:ReinforceEquipment(equippedSlotName, bagIndex, ???)
-- No — it calls ReinforceEquipment(barIndex, stoneIndex):
--     u61 = the bag slot of the EQUIPMENT being forged
--     u56 = the bag slot of the STONE
-- An equipped item is not in the bag, so it has to be unequipped
-- first, and the bag indexes are re-read after every unequip.
--
-- Verified live on a glove and a weapon:
--   Fort Stone        +1 per stone
--   Greater Fort      +2 per stone
--   Supreme Fort      +5 per stone
--   Greater Enhance   +0   (does not work on the equipment slots)
-- so only the Fort family is fed to the forge.
------------------------------------------------------------------
local FORT_STONES = { [1001] = 1, [1002] = 2, [1003] = 3 }   -- id -> priority

local function equippedUidOf(slot)
    local eq = equippedSlots()
    local it = eq[slot]
    return it and it.uid or nil, it
end

local function findBagByUid(uid)
    local b = base("bag")
    if type(b) ~= "table" or not b.count then return nil end
    for i = 1, b.count do
        local it = b[i]
        if type(it) == "table" and it.uid == uid then return i, it end
    end
end

-- Lowest-rank stone first, so the cheap ones are spent before the good ones.
local function findFortStone()
    local b = base("bag")
    if type(b) ~= "table" or not b.count then return nil end
    local bestIdx, bestPri, bestIt
    for i = 1, b.count do
        local it = b[i]
        if type(it) == "table" and it.id then
            local pri = FORT_STONES[tonumber(it.id)]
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

-- Forge one stone onto one slot. Returns true plus the new level.
local function reinforceSlot(slot)
    if not GameMgr then return false, 0, "no GameMgr" end
    local uid, cur = equippedUidOf(slot)
    if not uid then return false, 0, "nothing equipped" end
    local before = tonumber(cur.reinforce) or 0
    local cap = tonumber(S.reinforceCap) or 0
    if cap > 0 and before >= cap then return false, before, "at cap" end

    local si, sit = findFortStone()
    if not si then return false, before, "no fort stone" end

    local okUn = pcall(function() GameMgr:UnEquipEquipment(slot) end)
    if not okUn then return false, before, "unequip failed" end
    task.wait(0.35)

    local gi = findBagByUid(uid)
    local after = before
    if not gi then
        pcall(function() GameMgr:EquipEquipment(uid) end)
        return false, before, "lost item after unequip"
    end

    si = findFortStone()
    if si then
        pcall(function() GameMgr:ReinforceEquipment(gi, si) end)
        task.wait(0.35)
        local _, bIt = findBagByUid(uid)
        after = bIt and (tonumber(bIt.reinforce) or before) or before
    end

    -- always put it back, whatever happened above
    local gi2 = findBagByUid(uid)
    if gi2 then pcall(function() GameMgr:EquipEquipment(gi2) end) end
    task.wait(0.35)

    return after > before, after, (after > before) and nil or "no gain"
end

function S.reinforceOnce()
    if not GameMgr then return 0, "no GameMgr" end
    S.forge = S.forge or { total = 0, gain = 0, last = "-" }
    local slots = { "main", "helmet", "cuirass", "glove", "boots" }
    local budget = math.max(1, tonumber(S.reinforcePerTick) or 3)
    local done, lines = 0, {}

    for _, slot in ipairs(slots) do
        if done >= budget then break end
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

------------------------------------------------------------------
-- DISCARD: DiscardItem(index) — bag index, walks backwards.
-- Verified live: discarded a Helm from a chest, bag 9 -> 9 (chest +1).
------------------------------------------------------------------
function S.discardItem()
    local DM = getDataMgr()
    if not DM then return 0, "no DataMgr" end
    local b = base("bag")
    if type(b) ~= "table" or not b.count then return 0, "empty bag" end
    if not GameMgr then return 0, "no GameMgr" end

    local eq = base("equipData")
    local eqUid = {}
    if type(eq) == "table" and type(eq._array) == "table" then
        for _, it in pairs(eq._array) do
            if type(it) == "table" and it.uid then eqUid[it.uid] = true end
        end
    end

    local cap = tonumber(base("bagCapacity")) or 0
    local reserve = tonumber(S.discardReserve) or 3
    local n = 0
    local lines = {}

    S.discard = S.discard or { total = 0, last = "-" }

    for i = b.count, 1, -1 do
        local it = b[i]
        if type(it) == "table" and it.uid and it.id then
            local cfg = itemConfig(it.id)
            local sell = cfg and cfg.sell
            local t = cfg and tostring(cfg.type) or ""
            local name = cfg and tostring(cfg.name) or ""
            local isStone = isStone(cfg, name)
            local useAble = cfg and cfg.use == true
            local keep = eqUid[it.uid] or isStone or sell ~= false or useAble or t == "Chest"
            if not keep then
                local ok = pcall(function() GameMgr:DiscardItem(i) end)
                if ok then
                    n += 1
                    if #lines < 6 then
                        lines[#lines + 1] = name .. "#" .. tostring(it.id)
                    end
                end
            end
        end
    end

    S.discardStat.total += n
    S.discardStat.last = (n > 0 and table.concat(lines, ", ")) or "nothing to discard"
    return n, S.discardStat.last
end

-- Bag guard: discard junk when the bag crosses the capacity line.
function S.bagGuard()
    local cap = tonumber(base("bagCapacity")) or 0
    if cap <= 0 then return 0, "no cap" end
    local b = base("bag")
    local count = (type(b) == "table" and b.count) or 0
    local reserve = tonumber(S.discardReserve) or 3
    if count < cap - reserve then return 0, "below cap" end
    return S.discardItem()
end

------------------------------------------------------------------
-- FURNACE: merge stones into higher tiers
--
-- GameMgr:FurnaceItem(recipeId, times). Verified live:
--   FurnaceItem(1001, 1)  -> 5x Fort Stone + 100 coin consumed,
--   Greater Fort Stone did NOT appear: probability 15 is a PERCENT
--   success chance, not a guaranteed result.
--
-- FurnaceData is not in the client config bundle, it is fetched with
-- NetMgr:InvokeServer("GetConfigData", "FurnaceData"). Each recipe is
--   cost._array = { { "Item", <id>, <amount> }, { "Resources", "coin", <n> } }
--   get._array  = { { "Item"/"Resources", <id>, <amount> } }
--   probability = success % (15, 10, 50, ...)
------------------------------------------------------------------
local furnaceCache

function S.furnaceRecipes(force)
    if furnaceCache and not force then return furnaceCache end
    local NM = getManager("NetMgr")
    if not NM then return nil end
    local ok, v = pcall(function() return NM:InvokeServer("GetConfigData", "FurnaceData") end)
    if not ok or type(v) ~= "table" then return nil end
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
            list[#list + 1] = { id = tonumber(e.id), cost = cost, coin = coin, get = got,
                                p = tonumber(e.probability) or 0 }
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    furnaceCache = list
    return list
end

local function bagCountOfItem(itemId)
    local b = base("bag")
    if type(b) ~= "table" or not b.count then return 0 end
    local n = 0
    for i = 1, b.count do
        local it = b[i]
        if type(it) == "table" and tostring(it.id) == tostring(itemId) then
            n += tonumber(it.amount) or 1
        end
    end
    return n
end

-- A recipe is "stone only" when every item it eats is a real stone item.
-- The furnace tree also has alchemy recipes (mutagen / crystal chains) and
-- treasure chests, and those share script="Metal" with stones, so the check
-- is by name + type, not by script.
-- Verified: mutagen (1054-1056) and crystal (1500-1502) are Metal but not
-- named *Stone; "Reforge Stone Treasure" (1420) is a Chest.
local function isFurnaceStone(id)
    local cfg = itemConfig(tonumber(id))
    if not cfg then return false end
    if tostring(cfg.type) ~= "Item" then return false end
    return tostring(cfg.name or ""):lower():find("stone", 1, true) ~= nil
end

local function recipeStoneOnly(r)
    local any = false
    for id in pairs(r.cost) do
        if not isFurnaceStone(id) then return false end
        any = true
    end
    return any
end
S.recipeStoneOnly = recipeStoneOnly
S.isFurnaceStone = isFurnaceStone

-- Merging is a coin sink with a 10-50% success chance, and one Greater stone
-- is worth fewer forge levels than the 5 base stones it eats, so auto mode only
-- touches STONES YOU HAVE SURPLUS OF. With surplus = 10, a recipe that eats
-- 5x Fort Stone only fires while the bag holds 15+ of them.
local function surplusOk(r)
    local need = tonumber(S.furnaceSurplus) or 0
    if need <= 0 then return true end
    for id, amt in pairs(r.cost) do
        if bagCountOfItem(id) < amt + need then return false end
    end
    return true
end
S.surplusOk = surplusOk

function S.furnaceAffordable(recipe, coinFloor)
    if type(recipe) ~= "table" then return false end
    for id, amt in pairs(recipe.cost) do
        if bagCountOfItem(id) < amt then return false end
    end
    if recipe.coin > 0 then
        local coin = tonumber(base("coin")) or 0
        if coin - recipe.coin < (tonumber(coinFloor) or 0) then return false end
    end
    return true
end

-- One merge attempt per budget unit. Auto mode walks the chain from the
-- cheapest recipe up, so low tier stones are eaten first.
function S.furnaceOnce()
    if not GameMgr then return 0, "no GameMgr" end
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
        if attempts >= budget then break end
        local allowed = (want == 0) and (S.furnaceStonesOnly == false or recipeStoneOnly(r))
            or (want ~= 0 and r.id == want)
        local surplusGate = (want ~= 0) or surplusOk(r)
        if allowed and S.furnaceAffordable(r, floor) and surplusGate then
            local before = {}
            for _, g in ipairs(r.get) do before[g.id] = bagCountOfItem(g.id) end
            local ok = pcall(function() GameMgr:FurnaceItem(r.id, 1) end)
            if ok then
                attempts += 1
                task.wait(0.5)
                local won = false
                for _, g in ipairs(r.get) do
                    if bagCountOfItem(g.id) > (before[g.id] or 0) then won = true end
                end
                if won then wins += 1 end
                lines[#lines + 1] = string.format("r%d %s", r.id, won and "ok" or "fail")
            end
        end
    end

    local coin1 = tonumber(base("coin")) or 0
    if attempts > 0 then
        S.furnaceStat.attempts += attempts
        S.furnaceStat.wins += wins
        S.furnaceStat.coin += math.max(0, coin0 - coin1)
        S.furnaceStat.last = string.format("%d merge, %d ok  -%s coin",
            attempts, wins, fmt(math.max(0, coin0 - coin1)))
    elseif #lines == 0 then
        local reason = "nothing affordable"
        if want == 0 and S.furnaceStonesOnly ~= false then
            local blocked = 0
            for _, r in ipairs(list) do
                if recipeStoneOnly(r) and S.furnaceAffordable(r, floor) then blocked += 1 end
            end
            if blocked > 0 then reason = "stone stock below surplus rule" end
        end
        S.furnaceStat.last = reason
    end
    return attempts, S.furnaceStat.last
end

------------------------------------------------------------------
-- UI · Auto Flee (Farm tab)
------------------------------------------------------------------
local ff = section(T.Farm, "Auto Flee")
chk(ff, "autoFlee", {
    Label = "Enable Auto Flee",
    Value = S.autoFlee,
    Callback = function(_, v) S.autoFlee = v end,
})
cmb(ff, "fleeHp", {
    Label = "Flee below HP %",
    Placeholder = tostring(S.fleeHp),
    Items = { "0", "20", "30", "35", "40", "50" },
    Selected = tostring(S.fleeHp),
    NoAnimation = true,
    Callback = function(_, v) S.fleeHp = tonumber(v) or S.fleeHp end,
})
btn(ff, "setSafe", {
    Text = "Set Safe Spot Here",
    Callback = function()
        local _, hrp = playerHum()
        if not hrp then say("no HRP", "warning"); return end
        local p = hrp.Position
        S.safePos = { x = p.X, y = p.Y, z = p.Z }
        if S.sleepMode and S.saveSleepProfile then pcall(S.saveSleepProfile) end
        say(string.format("safe spot %.0f, %.0f, %.0f", p.X, p.Y, p.Z), "success")
    end,
})
local _, setFlee = textLabel(ff, "-")
local function refreshFlee()
    local hum = playerHum()
    setFlee(string.format("hp %s%%   safe spot %s",
        hum and string.format("%.0f", hum.Health / math.max(1, hum.MaxHealth) * 100) or "-",
        S.safePos and string.format("%.0f, %.0f, %.0f", S.safePos.x, S.safePos.y, S.safePos.z) or "not set"))
end
refreshFlee()

------------------------------------------------------------------
-- TAB: LOOT
------------------------------------------------------------------
local l1 = section(T.Loot, "Auto Pickup")
chk(l1, "autoPickup", {
    Label = "Enable Auto Pickup",
    Value = S.autoPickup,
    Callback = function(_, v) S.autoPickup = v end,
})
chk(l1, "pickStones", {
    Label = "Always pick up all Stones (enchant)",
    Value = S.pickStones,
    Callback = function(_, v) S.pickStones = v end,
})
cmb(l1, "pickMinQuality", {
    Label = "Pick up from quality",
    Placeholder = S.pickMinQuality,
    Items = PICK_ITEMS,
    Selected = S.pickMinQuality,
    NoAnimation = true,
    Callback = function(_, v) if type(v) == "string" then S.pickMinQuality = v end end,
})
local _, setLoot = textLabel(l1, "-")
local function refreshLoot()
    local b = base("bag")
    setLoot(string.format(
        "picked %d   skipped %d   stones %d\nbag %s\nlast %s",
        S.loot.picked, S.loot.skipped, S.loot.stones,
        tostring(b and b.count or "?"), tostring(S.loot.last or "-")))
end
refreshLoot()
btn(l1, "lootRefresh", { Text = "Refresh", Callback = refreshLoot })
btn(l1, "applyFilter", {
    Text = "Apply to In-Game Pickup Filter",
    Callback = function()
        local DM = getDataMgr()
        if not DM then say("no DataMgr", "warning"); return end
        local rank = PICK_MIN[S.pickMinQuality] or 0
        local val = rank < 1 and 1 or math.clamp(rank, 1, 5)
        local ok = pcall(function() DM:ChangeSetting("PickFilter", val) end)
        say(ok and ("game filter = " .. val) or "set failed", ok and "success" or "warning")
    end,
})

local l4 = section(T.Loot, "Auto Discard")
chk(l4, "discard", {
    Label = "Enable Auto Discard",
    Value = S.discard,
    Callback = function(_, v) S.discard = v end,
})
cmb(l4, "discardReserve", {
    Label = "Reserve bag space",
    Placeholder = tostring(S.discardReserve),
    Items = { "0", "1", "2", "3", "5" },
    Selected = tostring(S.discardReserve),
    NoAnimation = true,
    Callback = function(_, v) S.discardReserve = tonumber(v) or S.discardReserve end,
})
local _, setDiscard = textLabel(l4, "-")
local function refreshDiscard()
    local d = S.discardStat or {}
    setDiscard(string.format("discarded %d   last %s", tonumber(d.total) or 0, tostring(d.last or "-")))
end
refreshDiscard()
btn(l4, "discardNow", {
    Text = "Discard Junk Now",
    Callback = function()
        local n = S.discardItem()
        refreshDiscard()
        say(string.format("discarded %d", n), n > 0 and "success" or "warning")
    end,
})

local l2 = section(T.Loot, "Auto Sell")
chk(l2, "autoSell", {
    Label = "Enable Auto Sell Junk",
    Value = S.autoSell,
    Callback = function(_, v) S.autoSell = v end,
})
cmb(l2, "sellMode", {
    Label = "Sell rule",
    Placeholder = S.sellMode,
    Items = { "Sell", "Upgrade Only" },
    Selected = S.sellMode,
    NoAnimation = true,
    Callback = function(_, v) if type(v) == "string" then S.sellMode = v end end,
})
cmb(l2, "sellMaxQuality", {
    Label = "Sell up to quality (Sell rule)",
    Placeholder = S.sellMaxQuality,
    Items = { "Common", "Elite", "Epic", "Legend", "Myth" },
    Selected = S.sellMaxQuality,
    NoAnimation = true,
    Callback = function(_, v) if type(v) == "string" then S.sellMaxQuality = v end end,
})
cmb(l2, "sellSkipType", {
    Label = "Never sell type containing",
    Placeholder = S.sellSkipType,
    Items = { "None", "Weapon", "Equip", "Boots", "Helmet", "Glove", "Cuirass" },
    Selected = S.sellSkipType,
    NoAnimation = true,
    Callback = function(_, v) if type(v) == "string" then S.sellSkipType = v end end,
})
chk(l2, "sellKeepStones", {
    Label = "Never sell Stones (enchant)",
    Value = S.sellKeepStones,
    Callback = function(_, v) S.sellKeepStones = v end,
})
local _, setSell = textLabel(l2, "-")
local function refreshSell()
    local b = base("bag")
    local coin = tonumber(base("coin")) or 0
    setSell(string.format("sold total %d (+%s coin)\nbag %s   coin %s\nlast %s",
        S.sell.sold, fmt(S.sell.coin), tostring(b and b.count or "?"),
        fmt(coin), tostring(S.sell.last or "-")))
end
refreshSell()
btn(l2, "sellJunk", {
    Text = "Sell Junk Now",
    Callback = function()
        local removed, left, targets, gain = sellJunkOnce()
        refreshSell()
        say(string.format("sold %d / %d (+%s coin), bag %s",
            removed or 0, targets or 0, fmt(gain or 0), tostring(left)),
            (removed or 0) > 0 and "success" or "warning")
    end,
})

local l3 = section(T.Loot, "Loot Info", false)
textLabel(l3,
    "Drop event versi game: objek drop punya uid + quality.\n" ..
    "Auto pickup memanggil PickUp() hanya untuk drop yang\n" ..
    "lolos filter (terbukti jalan).\n\n" ..
    "Stones (Fort/Enhance/Enchant/Reforge/Extract/Divine/\n" ..
    "Reroll...) selalu diambil walau filter tinggi, karena\n" ..
    "semua stone ber-script 'Metal' dan dipakai buat enchant.\n\n" ..
    "Auto sell memakai jalur yang sama dengan tombol Sell di\n" ..
    "panel game (SellAllItem dengan daftar index bag), lalu\n" ..
    "menghitung item yang benar-benar hilang + coin yang masuk.\n" ..
    "Item yang sedang di-equip, stone, potion, chest, dan\n" ..
    "item sell=false tidak pernah ikut terjual.\n\n" ..
    "Auto discard memakai DiscardItem(index) — kebalikannya,\n" ..
    "membuang item sell=false yang bukan stone/potion/chest.\n" ..
    "Bag guard membuang junk hanya saat bag menembus kapasitas.")

------------------------------------------------------------------
-- TAB: GEAR
------------------------------------------------------------------
local g1 = section(T.Gear, "Auto Equip")
local refreshGear   -- forward declaration: buttons below capture this local
chk(g1, "autoEquip", {
    Label = "Enable Auto Equip Best Gear",
    Value = S.autoEquip,
    Callback = function(_, v) S.autoEquip = v end,
})
cmb(g1, "equipMinGain", {
    Label = "Only swap if score gain %",
    Placeholder = tostring(S.equipMinGain),
    Items = { "0", "5", "10", "20", "30" },
    Selected = tostring(S.equipMinGain),
    NoAnimation = true,
    Callback = function(_, v) S.equipMinGain = tonumber(v) or S.equipMinGain end,
})
chk(g1, "respectManual", {
    Label = "Keep gear I equipped by hand",
    Value = S.respectManual,
    Callback = function(_, v)
        S.respectManual = v
        if not v then S.releaseHolds() end
    end,
})
cmb(g1, "equipManualGain", {
    Label = "Hand-picked gear: replace when +% better",
    Placeholder = (S.equipManualGain < 0) and "never" or tostring(S.equipManualGain),
    Items = { "never", "25", "50", "80", "120" },
    Selected = (S.equipManualGain < 0) and "never" or tostring(S.equipManualGain),
    NoAnimation = true,
    Callback = function(_, v)
        if v == "never" then
            S.equipManualGain = -1
        else
            S.equipManualGain = tonumber(v) or S.equipManualGain
        end
    end,
})
btn(g1, "releaseHold", {
    Text = "Release Manual Picks",
    Callback = function()
        S.releaseHolds()
        refreshGear()
        say("manual gear picks released", "success")
    end,
})
cmb(g1, "equipBasis", {
    Label = "Score basis",
    Placeholder = S.equipBasis,
    Items = { "Combat stats", "Game value" },
    Selected = S.equipBasis,
    NoAnimation = true,
    Callback = function(_, v) if type(v) == "string" then S.equipBasis = v end end,
})
local _, setGear = textLabel(g1, "-")
function refreshGear()
    local eq = equippedSlots()
    local lines = {}
    for _, slot in ipairs({ "main", "helmet", "cuirass", "glove", "boots" }) do
        local it = eq[slot]
        if it then
            local cfg = itemConfig(it.id)
            lines[#lines + 1] = string.format("%-7s %s", slot,
                cfg and tostring(cfg.name) or tostring(it.id))
        else
            lines[#lines + 1] = string.format("%-7s -", slot)
        end
    end
    local best = S.gear.best or {}
    local ups = {}
    for slot, cand in pairs(best) do
        local cur = eq[slot]
        local curScore = cur and equipScore(cur) or 0
        if cand.score > curScore then
            ups[#ups + 1] = string.format("upgrade %s -> %s (%.0f > %.0f)",
                slot, tostring(cand.name), cand.score, curScore)
        end
    end
    local held = {}
    for slot, uid in pairs(S.gear.hold or {}) do
        local it = eq[slot]
        if it and it.uid == uid then held[#held + 1] = slot end
    end
    setGear(string.format("%s\n\nequipped total %d\n%s\nheld %s\nlast %s",
        table.concat(lines, "\n"), S.gear.equipped,
        (#ups > 0) and table.concat(ups, "\n") or "no upgrades in bag",
        (#held > 0) and table.concat(held, ", ") or "-",
        tostring(S.gear.last or "-")))
end
btn(g1, "equipBest", {
    Text = "Equip Best Now",
    Callback = function()
        local n, summary = equipBestOnce(true)
        refreshGear()
        say(n > 0 and ("equipped " .. n .. ": " .. summary) or "already best gear",
            n > 0 and "success" or "info")
    end,
})
btn(g1, "previewBest", {
    Text = "Preview Best (no changes)",
    Callback = function()
        local _, summary, preview = equipBestOnce(false)
        refreshGear()
        local lines = {}
        for _, slot in ipairs({ "main", "helmet", "cuirass", "glove", "boots" }) do
            local p = preview[slot]
            if p then
                lines[#lines + 1] = (p.better and "* " or "  ") .. slot .. "\n    now: " ..
                    (p.cur and statLine(p.cur, itemConfig(p.cur.id)) or "-") ..
                    "\n    bag: " .. statLine(p.best.item, p.best.cfg)
            end
        end
        say(#lines > 0 and ("gear preview\n" .. table.concat(lines, "\n"))
            or (summary ~= "" and summary or "no gear in bag"), "info")
    end,
})
btn(g1, "refreshGear", { Text = "Refresh", Callback = refreshGear })
refreshGear()

local g2 = section(T.Gear, "Auto Forge (reinforce)")
chk(g2, "reinforce", {
    Label = "Enable auto-forge with Fort Stones",
    Value = S.reinforce,
    Callback = function(_, v) S.reinforce = v end,
})
cmb(g2, "reinforceCap", {
    Label = "Stop at level (0 = no limit)",
    Placeholder = tostring(S.reinforceCap),
    Items = { "0", "5", "10", "15", "20", "30", "50" },
    Selected = tostring(S.reinforceCap),
    NoAnimation = true,
    Callback = function(_, v) S.reinforceCap = tonumber(v) or S.reinforceCap end,
})
cmb(g2, "reinforcePerTick", {
    Label = "Stones per pass",
    Placeholder = tostring(S.reinforcePerTick),
    Items = { "1", "2", "3", "5", "8" },
    Selected = tostring(S.reinforcePerTick),
    NoAnimation = true,
    Callback = function(_, v) S.reinforcePerTick = tonumber(v) or S.reinforcePerTick end,
})
cmb(g2, "reinforceSlots", {
    Label = "Which slots",
    Placeholder = S.reinforceSlots,
    Items = { "All", "main", "helmet", "cuirass", "glove", "boots" },
    Selected = S.reinforceSlots,
    NoAnimation = true,
    Callback = function(_, v) if type(v) == "string" then S.reinforceSlots = v end end,
})
local _, setForge = textLabel(g2, "-")
local function refreshForge()
    local f = S.forge or {}
    local eq = equippedSlots()
    local lv = {}
    for _, slot in ipairs({ "main", "helmet", "cuirass", "glove", "boots" }) do
        local it = eq[slot]
        if it then lv[#lv + 1] = slot .. " " .. tostring(it.reinforce or 0) end
    end
    setForge(string.format("stones spent %d\nrf  %s\nlast %s",
        tonumber(f.total) or 0,
        (#lv > 0) and table.concat(lv, "  ") or "none equipped",
        tostring(f.last or "-")))
end
refreshForge()
btn(g2, "forgeNow", {
    Text = "Forge Now (equipped, 1 stone each)",
    Callback = function()
        local n, last = S.reinforceOnce()
        refreshForge()
        refreshGear()
        say(n > 0 and ("forged " .. n .. " stone(s): " .. tostring(last)) or tostring(last),
            n > 0 and "success" or "warning")
    end,
})

local g3 = section(T.Gear, "Auto Furnace (merge stones)")
chk(g3, "furnace", {
    Label = "Enable auto merge stones",
    Value = S.furnace,
    Callback = function(_, v) S.furnace = v end,
})
chk(g3, "furnaceStonesOnly", {
    Label = "Stone recipes only (safe)",
    Value = S.furnaceStonesOnly,
    Callback = function(_, v) S.furnaceStonesOnly = v end,
})
cmb(g3, "furnaceRecipe", {
    Label = "Recipe (0 = auto, stone upgrades only)",
    Placeholder = (S.furnaceRecipe == 0) and "Auto (cheapest first)" or tostring(S.furnaceRecipe),
    Items = { "0", "1001", "1002", "1003", "1004", "1005", "1006" },
    Selected = tostring(S.furnaceRecipe),
    NoAnimation = true,
    Callback = function(_, v) S.furnaceRecipe = tonumber(v) or 0 end,
})
cmb(g3, "furnacePerTick", {
    Label = "Merges per pass",
    Placeholder = tostring(S.furnacePerTick),
    Items = { "1", "2", "3", "5", "10" },
    Selected = tostring(S.furnacePerTick),
    NoAnimation = true,
    Callback = function(_, v) S.furnacePerTick = tonumber(v) or S.furnacePerTick end,
})
cmb(g3, "furnaceCoinFloor", {
    Label = "Keep at least this coin",
    Placeholder = tostring(S.furnaceCoinFloor),
    Items = { "0", "100", "1000", "10000", "100000" },
    Selected = tostring(S.furnaceCoinFloor),
    NoAnimation = true,
    Callback = function(_, v) S.furnaceCoinFloor = tonumber(v) or S.furnaceCoinFloor end,
})
cmb(g3, "furnaceSurplus", {
    Label = "Only merge if surplus of stone",
    Placeholder = tostring(S.furnaceSurplus),
    Items = { "0", "5", "10", "20", "50" },
    Selected = tostring(S.furnaceSurplus),
    NoAnimation = true,
    Callback = function(_, v) S.furnaceSurplus = tonumber(v) or S.furnaceSurplus end,
})
local _, setFurnace = textLabel(g3, "-")
local function refreshFurnace()
    local f = S.furnaceStat or {}
    setFurnace(string.format("merges %d   ok %d   coin spent %s\nlast %s",
        tonumber(f.attempts) or 0, tonumber(f.wins) or 0,
        fmt(tonumber(f.coin) or 0), tostring(f.last or "-")))
end
refreshFurnace()
btn(g3, "furnacePreview", {
    Text = "Preview (what can I merge)",
    Callback = function()
        local list = S.furnaceRecipes(true)
        if not list then say("no furnace data", "warning"); return end
        local lines, coin = {}, tonumber(base("coin")) or 0
        for _, r in ipairs(list) do
            local stoneOnly = S.recipeStoneOnly and S.recipeStoneOnly(r)
            local ok = S.furnaceAffordable(r, S.furnaceCoinFloor)
                and ((tonumber(S.furnaceRecipe) or 0) ~= 0 or S.surplusOk(r))
            local cost = {}
            for id, amt in pairs(r.cost) do
                local cfg = itemConfig(tonumber(id))
                cost[#cost + 1] = string.format("%dx %s", amt, cfg and tostring(cfg.name) or tostring(id))
            end
            if r.coin > 0 then cost[#cost + 1] = fmt(r.coin) .. " coin" end
            local got = {}
            for _, g in ipairs(r.get) do
                local cfg = itemConfig(tonumber(g.id))
                got[#got + 1] = string.format("%dx %s", g.amount, cfg and tostring(cfg.name) or tostring(g.id))
            end
            lines[#lines + 1] = string.format("%s  %s\n   cost %s -> %s  (%d%%)%s",
                (ok and stoneOnly) and "*" or " ", "r" .. r.id,
                table.concat(cost, " + "), table.concat(got, " + "), r.p,
                stoneOnly and "" or "  [bukan stone]")
        end
        say("furnace " .. fmt(coin) .. " coin\n" .. table.concat(lines, "\n"), "info")
    end,
})
btn(g3, "furnaceNow", {
    Text = "Merge Now",
    Callback = function()
        local n, last = S.furnaceOnce()
        refreshFurnace()
        say(n > 0 and ("merged " .. n .. ": " .. tostring(last)) or tostring(last),
            n > 0 and "success" or "warning")
    end,
})

local g4 = section(T.Gear, "How scoring works", false)
textLabel(g4,
    "Furnace = merge stone, bukan buang item:\n" ..
    "- FurnaceItem(recipeId, times), sama dengan panel game.\n" ..
    "- Contoh r1001: 5x Fort Stone + 100 coin -> 1 Greater\n" ..
    "  Fort Stone, tapi cuma 15% peluang sukses.\n" ..
    "- Angka probability di FurnaceData = persen sukses.\n" ..
    "  Sudah diuji: 5 stone + 100 coin hangus, hasil nol.\n" ..
    "- Pohon resep juga punya jalur alchemy (mutagen, crystal)\n" ..
    "  dan chest 'Reforge Stone Treasure' yang script-nya Metal\n" ..
    "  sama seperti stone. Auto mode cuma menerima resep yang\n" ..
    "  SEMUA bahannya item bertipe Item dan bernama *Stone.\n" ..
    "- Merge itu coin sink: 1 Greater Fort = +2 level, padahal\n" ..
    "  5 Fort Stone = +5 level. Jadi auto mode hanya merge\n" ..
    "  kalau stok stone memang surplus (lihat setting surplus).\n" ..
    "- Kalau resep dipilih manual (bukan 0), hub menurutinya.\n" ..
    "- Hub baca resep langsung dari server tiap Preview,\n" ..
    "  jadi resep baru ikut kebaca otomatis.\n\n" ..
    "Forge = ReinforceEquipment(indexEquipDiBag, indexStoneDiBag),\n" ..
    "jalur yang sama dengan tombol Forge di ForgePanel.\n" ..
    "Item yang sedang di-equip tidak ada di bag, jadi hub\n" ..
    "unequip dulu, forge, lalu equip balik (sudah diuji).\n\n" ..
    "Nilai per stone (diuji live):\n" ..
    "  Fort Stone        +1 level\n" ..
    "  Greater Fort      +2 level\n" ..
    "  Supreme Fort      +5 level\n" ..
    "  Greater Enhance   +0 (tidak berlaku untuk equip)\n" ..
    "Makanya cuma keluarga Fort yang dipakai, dari yang\n" ..
    "paling murah dulu.\n\n" ..
    "Skor gear:\n" ..
    "Utility.Tool.GetEquipmentSorce (price x quality x level x\n" ..
    "reinforce). Slot: Weapon=main, Helmet, Cuirass, Glove, Boots.\n" ..
    "Equip lewat GameMgr:EquipEquipment(index), sama dengan\n" ..
    "tombol Equip di EquipTipPanel.")

task.spawn(function()
    while S.gen == MYGEN do
        task.wait(3)
        if S.autoSell and S.gen == MYGEN then
            pcall(sellJunkOnce)
            pcall(refreshSell)
        end
    end
end)

task.spawn(function()
    while S.gen == MYGEN do
        task.wait(5)
        if S.autoEquip and S.gen == MYGEN then
            pcall(function() equipBestOnce(true) end)
            pcall(refreshGear)
        end
    end
end)

------------------------------------------------------------------
-- TAB: QUEST
------------------------------------------------------------------
local q1 = section(T.Quest, "Auto Quest")
chk(q1, "autoQuest", {
    Label = "Enable Auto Quest",
    Value = S.autoQuest,
    Callback = function(_, v) S.autoQuest = v end,
})
cmb(q1, "maxActiveTasks", {
    Label = "Max active tasks",
    Placeholder = tostring(S.maxActiveTasks),
    Items = { "1", "2", "3" },
    Selected = tostring(S.maxActiveTasks),
    NoAnimation = true,
    Callback = function(_, v) S.maxActiveTasks = tonumber(v) or S.maxActiveTasks end,
})
local _, setQuest = textLabel(q1, "-")
local function refreshQuest()
    local m = taskInfoMap()
    local n = 0
    if m then for _ in pairs(m) do n += 1 end end
    setQuest(string.format("active %d   max %d\nstate %s", n, S.maxActiveTasks, tostring(S.quest.state or "-")))
end
refreshQuest()
btn(q1, "claimTasks", {
    Text = "Claim Finished",
    Callback = function()
        local n = claimFinished()
        refreshQuest()
        say(n .. " task reward claimed", n > 0 and "success" or "info")
    end,
})
btn(q1, "startTask", {
    Text = "Start Next Task",
    Callback = function()
        local g = startNext()
        refreshQuest()
        say(g and ("started " .. tostring(g)) or "no new task", g and "success" or "warning")
    end,
})
btn(q1, "refreshQuest", { Text = "Refresh", Callback = refreshQuest })

task.spawn(function()
    while S.gen == MYGEN do
        task.wait(2)
        if S.autoQuest and S.gen == MYGEN then
            local claimed = 0
            pcall(function() claimed = claimFinished() end)
            local active = 0
            local m = taskInfoMap()
            if m then for _ in pairs(m) do active += 1 end end
            local started = nil
            if active < S.maxActiveTasks then
                pcall(function() started = startNext() end)
            end
            -- Drive the tracked story task forward. This is what makes the chain
            -- actually progress instead of parking on the first dialogue step.
            local step = nil
            if S.questChain then pcall(function() step = S.questChain() end) end
            S.quest.state = string.format("active %d  claimed %d  %s", active, claimed, tostring(step or started or "-"))
            pcall(refreshQuest)
        end
    end
end)

task.spawn(function()
    while S.gen == MYGEN do
        task.wait(1)
        pcall(refreshLoot)
        pcall(refreshSell)
        pcall(refreshFlee)
        pcall(refreshGear)
        pcall(refreshMail)
        pcall(refreshUse)
        pcall(refreshDiscard)
        pcall(refreshForge)
        pcall(refreshFurnace)
    end
end)

task.spawn(function()
    while S.gen == MYGEN do
        task.wait(6)
        if S.furnace and S.gen == MYGEN then
            pcall(S.furnaceOnce)
            pcall(refreshFurnace)
        end
    end
end)

task.spawn(function()
    while S.gen == MYGEN do
        task.wait(4)
        if S.discard and S.gen == MYGEN then
            pcall(S.bagGuard)
            pcall(refreshDiscard)
        end
    end
end)

task.spawn(function()
    while S.gen == MYGEN do
        task.wait(4)
        if S.autoUse and S.gen == MYGEN then
            pcall(S.useItemsOnce)
            pcall(refreshUse)
        end
    end
end)

task.spawn(function()
    while S.gen == MYGEN do
        task.wait(4)
        if S.reinforce and S.gen == MYGEN then
            pcall(S.reinforceOnce)
            pcall(refreshForge)
            pcall(refreshGear)
        end
    end
end)

task.spawn(function()
    while S.gen == MYGEN do
        task.wait(6)
        if S.autoMail and S.gen == MYGEN and #S.mailKeys() > 0 then
            pcall(S.claimMail)
            pcall(refreshMail)
        end
    end
end)

-- Attributes: a level-up adds 3 points, so this only has work to do every so
-- often. Cheap to poll, and the server rejects an overspend anyway.
task.spawn(function()
    while S.gen == MYGEN do
        task.wait(8)
        if S.autoAttr and S.gen == MYGEN then
            local ok = pcall(S.spendAttributes)
            if ok then pcall(refreshAttr) end
        end
    end
end)

-- Talents: unlocked talents are permanent free stats. Re-checked slowly because
-- the pool only changes on level-up.
task.spawn(function()
    while S.gen == MYGEN do
        task.wait(20)
        if S.autoTalent and S.gen == MYGEN then
            local ok = pcall(S.spendTalents)
            if ok then pcall(refreshTalent) end
        end
    end
end)

-- Quest mob upkeep: TaskInfo.1001 stops feeding spawns once its queue drains,
-- which is why the map falls back to the two placeholder Targets and the farm
-- goes quiet. Re-arming the tracked task refills it.
task.spawn(function()
    while S.gen == MYGEN do
        task.wait(math.max(10, S.taskRepopEvery))
        if S.autoTaskRepop and S.gen == MYGEN and S.farmOn then
            local ok = pcall(S.repopTask)
            if ok then pcall(refreshRepop) end
        end
    end
end)

-- BOOT
------------------------------------------------------------------
UI.tabs(Window, {
    { name = "Farm",       tab = T.Farm },
    { name = "Loot",       tab = T.Loot },
    { name = "Gear",       tab = T.Gear },
    { name = "Quest",      tab = T.Quest },
    { name = "Combat",     tab = T.Combat },
    { name = "Character",  tab = T.Char },
    { name = "Data",       tab = T.Data },
    { name = "Automation", tab = T.Auto },
    { name = "Info",       tab = T.Info },
    { name = "Mail",       tab = T.Mail },
    { name = "Use",        tab = T.Use },
    { name = "About",      tab = T.About },
}, Layout)
end -- buildUI

buildUI()
BUILDING = false

S.farmConn = RunService.Heartbeat:Connect(function()
    if S.gen ~= MYGEN then return end
    pcall(ensureMeterHooks)
    pcall(farmTick)
    pcall(decayMeter)
    if S.autoFleeTick then pcall(S.autoFleeTick) end
    if S.farmOn then
        local now = os.clock()
        if now - Boot.lastTry > 2 then
            Boot.lastTry = now
            pcall(autoMapTick)
            if not getCP() then pcall(buildClientPlayer) end
        end
        pcall(bodyWatch)
    end
end)

-- A dead or missing body stops the farm silently: farmTick returns early and the
-- HUD keeps showing the last numbers, which is exactly the state that wastes an
-- overnight run. Re-request a body every few seconds while the world is loaded.
function bodyWatch()
    local w = tonumber(base("world"))
    if not w or w == 1000 then return end   -- lobby has its own entry path
    local lp = getLP()
    local ch = lp and lp.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local alive = hum and hum.Health > 0
    if alive then
        Boot.bodyTry = 0
    else
        local now = os.clock()
        if now - (Boot.bodyAt or 0) >= 8 then
            Boot.bodyAt = now
            Boot.bodyTry = (Boot.bodyTry or 0) + 1
            local GM = getManager("GameMgr")
            if GM and (ch == nil or Boot.bodyTry >= 2) then
                pcall(function() GM:PlayerRespawn({}) end)
                say(string.format("body missing on map %d — respawning", w), "warn")
                Boot.bodyTry = 0
            end
        end
    end

    -- Half-loaded client: the character exists but the bag never initialised, so
    -- no weapon is equipped and skill 101 (the basic attack) was never bound.
    -- That happens on some maps: the "FinishLoad" event that BagMgr listens on is
    -- never fired, so the farm sits at 0 hits forever while everything looks fine.
    -- Firing it by hand rebuilds the bag, equips `main`, and binds the attack.
    local me = getCP()
    if not me then return end
    local hasAtk = me.skillList and me.skillList[101] ~= nil
    if hasAtk then
        Boot.repairAt = 0
        Boot.repairFails = 0
        return
    end
    local now2 = os.clock()
    if now2 - (Boot.repairAt or 0) < 10 then return end
    Boot.repairAt = now2
    local okEv = pcall(function() me:TrigerEvent("FinishLoad") end)
    local okEq = pcall(function() me:EquipItem("main") end)
    if okEv or okEq then
        say(string.format("map %d: attack skill unbound — rebuilt bag/equip", w), "warn")
    end

    -- If the rebuild does not stick, this map cannot be farmed at all: the bag
    -- module never initialised on this world and the attack stays unbound, so the
    -- character stands there for the whole night with 0 hits. Give it three
    -- attempts, then drop back to a map that is known to load cleanly.
    Boot.repairFails = (Boot.repairFails or 0) + 1
    if Boot.repairFails >= 3 then
        Boot.repairFails = 0
        -- Fall back to the map that last farmed successfully rather than a
        -- hardcoded one: on this account the good map moves forward with level.
        local back = tonumber(Boot.lastGoodMap) or 1002
        if w ~= back then
            S.mapId = back
            say(string.format("map %d cannot bind attack — falling back to %d", w, back), "warn")
            pcall(function() S.requestMap(back) end)
        end
    end
end

S.windowVisible = true
S.setWindowVisible(true)

say(string.format("online — farm %s | target %s | %d casts / %dms",
    S.farmOn and "on" or "off", S.targetMode, S.castsPerTick, S.burstEvery))

return "NSMW CURSED READY"
