-- Shared loader: detects the game, fetches its hub, and replaces any previous session.
local base = "https://raw.githubusercontent.com/88vt/nsmw-hub/main/"

-- Matches all sub-places of multi-place experiences.
local universes = {
    [5750914919] = "fisch",
    [6701277882] = "fishit",
    [9289091799] = "dance",
    [10740316645] = "anime",
    [10776505075] = "buildanai",
    [3647333358] = "evade",
    [6170143659] = "demonology",
    [9501409571] = "cursed",
    [10776692342] = "snipeanimals",
    [4777817887] = "bladeball",
    [5166944221] = "deathball",
    [6739698191] = "violencedistrict",
    [10310616158] = "taleofcultivation",
    [9710094699] = "rpgincremental",
}

local function die(msg)
    warn("[nsmw] " .. tostring(msg))
    return nil
end

local slug = universes[game.GameId] or "universal"

do
    local missing = {}
    local function need(ok, name)
        if not ok then
            missing[#missing + 1] = name
        end
    end
    need(type(getgenv) == "function", "getgenv")
    need(type(loadstring) == "function", "loadstring")
    need(type(game.HttpGet) == "function", "HttpGet")
    if slug == "dance" then
        need(type(filtergc) == "function", "filtergc")
        need(type(debug) == "table" and type(debug.getupvalues) == "function", "debug.getupvalues")
    elseif slug == "evade" then
        need(type(debug) == "table" and type(debug.getupvalue) == "function", "debug.getupvalue")
    end
    if #missing > 0 then
        return die("executor missing: " .. table.concat(missing, ", "))
    end
end

local env = getgenv()
env.__NSMW = env.__NSMW or {}

local function compile(path)
    local ok, body = pcall(function()
        return game:HttpGet(base .. path)
    end)
    if not ok or type(body) ~= "string" or #body < 64 then
        return nil, path .. ": download failed: " .. tostring(body)
    end
    return loadstring(body, "=" .. path)
end

local chunk, err = compile("games/" .. slug .. ".luau")
if not chunk then
    return die(err)
end
local buildUI, uiErr = compile("ui/lib.luau")
if not buildUI then
    return die(uiErr)
end
local ready, library = pcall(buildUI)
if not ready or type(library) ~= "table" or library.version ~= 2 or type(library.new) ~= "function" then
    return die("UI initialization failed: " .. tostring(library))
end

if slug == "evade" or slug == "universal" then
    local avatar, why = compile("ui/avatar.luau")
    if not avatar then
        return die(why)
    end
    env.NSMW_AVATAR = avatar()
end

local prev = env.__NSMW[slug]
if prev and type(prev.unload) == "function" then
    pcall(prev.unload)
end
env.NSMW_GUI = library

local ok, result = xpcall(chunk, debug.traceback)
if not ok then
    return die("runtime: " .. tostring(result))
end

local handle = {
    slug = slug,
    version = type(result) == "table" and result.version or tostring(result),
}

function handle.unload()
    if type(result) == "table" and type(result.unload) == "function" then
        pcall(result.unload)
    end
    if env.__NSMW and env.__NSMW[slug] == handle then
        env.__NSMW[slug] = nil
    end
end

env.__NSMW[slug] = handle
return handle
