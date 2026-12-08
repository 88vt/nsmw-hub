--[[
    NSMW loader
    Detects the game, loads games/<slug>.luau, keeps one instance per game.

    Base URL points at the public repo. Add a game by adding its place id to
    PLACES and dropping games/<slug>.luau next to this file.
]]

local BASE = "https://raw.githubusercontent.com/88vt/nsmw-hub/main/"

-- Inline on purpose: a separate registry file would cost one more request for
-- the same table. Add games here.
local PLACES = {
    [101348054552567] = { slug = "dance",  name = "Dance Now!" },
    [79389059854988]  = { slug = "anime",  name = "My Anime Mine" },
    [9872472334]      = { slug = "evade",  name = "Evade" },
    [10324347967]     = { slug = "evade",  name = "Evade (Social Space)" },
    [76864623342260]  = { slug = "cursed", name = "Cursed Blade" },
}

local function die(msg)
    warn("[nsmw] " .. tostring(msg))
    return nil
end

-- Only what the selected hub actually uses. The thin mobile executors that
-- miss filtergc still run the three hubs that do not touch it.
local place = PLACES[game.PlaceId]
if not place then
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "NSMW",
            Text = "This game is not supported.",
            Duration = 5,
        })
    end)
    return die(("unsupported game %d (%s)"):format(game.PlaceId, tostring(game.Name)))
end

do
    local missing = {}
    local function need(ok, name)
        if not ok then missing[#missing + 1] = name end
    end
    need(type(getgenv) == "function", "getgenv")
    need(type(loadstring) == "function", "loadstring")
    need(type(game.HttpGet) == "function", "HttpGet")
    if place.slug == "dance" then
        need(type(filtergc) == "function", "filtergc")
        need(type(debug) == "table" and type(debug.getupvalues) == "function",
            "debug.getupvalues")
    elseif place.slug == "evade" then
        need(type(debug) == "table" and type(debug.getupvalue) == "function",
            "debug.getupvalue")
    end
    if #missing > 0 then
        return die("executor missing: " .. table.concat(missing, ", "))
    end
end

local G = getgenv()
G.__NSMW = G.__NSMW or {}

-- Reload replaces instead of stacking: the previous build is asked to take its
-- hooks and windows down first. Same idea as G.COLD inside the hub.
local prev = G.__NSMW[place.slug]
if prev and type(prev.unload) == "function" then pcall(prev.unload) end

if BASE == "" or BASE:sub(-1) ~= "/" then
    return die("invalid BASE — it must end with a slash")
end

local function fetch(path)
    local ok, body = pcall(function() return game:HttpGet(BASE .. path) end)
    if not ok or type(body) ~= "string" or #body < 64 then
        return nil, tostring(body)
    end
    return body
end

local src, err = fetch("games/" .. place.slug .. ".luau")
if not src then return die("download failed: " .. tostring(err)) end

-- Shared window/About layout. Optional: a hub run directly still fetches this
-- itself, and a cached copy from the previous load is fine if this fails.
do
    local uiSrc = fetch("ui/init.luau")
    if uiSrc then
        local uiChunk = loadstring(uiSrc, "=nsmw-ui")
        if uiChunk then
            local okUI, ui = pcall(uiChunk)
            if okUI and type(ui) == "table" then G.NSMW_UI = ui end
        end
    end
end

local chunk, parseErr = loadstring(src, "=" .. place.slug)
if not chunk then return die("parse failed: " .. tostring(parseErr)) end

local ok, result = xpcall(chunk, debug.traceback)
if not ok then return die("runtime: " .. tostring(result)) end

local handle = {
    slug = place.slug,
    version = type(result) == "table" and result.version or tostring(result),
}

function handle.unload()
    if type(result) == "table" and type(result.unload) == "function" then
        pcall(result.unload)
    end
    if G.__NSMW and G.__NSMW[place.slug] == handle then
        G.__NSMW[place.slug] = nil
    end
end

G.__NSMW[place.slug] = handle
return handle
