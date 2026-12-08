--[[
    NSMW loader
    Detects the game, loads games/<slug>.luau, keeps one instance per game.

    One line to change: BASE. Fill it after the first push and the loader is
    live. Until then, run games/nsmw.luau directly in the executor.
]]

local BASE = "" -- "https://raw.githubusercontent.com/<user>/<repo>/main/"

-- Inline on purpose: a separate registry file would cost one more request for
-- the same table. Add games here.
local PLACES = {
    [101348054552567] = { slug = "nsmw", name = "Dance Now!" },
}

local function die(msg)
    warn("[nsmw] " .. tostring(msg))
    return nil
end

-- The hub itself depends on these. Check before downloading so a thin mobile
-- executor fails with a sentence instead of a stack trace mid-match.
do
    local missing = {}
    if type(getgenv) ~= "function" then missing[#missing + 1] = "getgenv" end
    if type(loadstring) ~= "function" then missing[#missing + 1] = "loadstring" end
    if type(filtergc) ~= "function" then missing[#missing + 1] = "filtergc" end
    if type(debug) ~= "table" or type(debug.getupvalues) ~= "function" then
        missing[#missing + 1] = "debug.getupvalues"
    end
    if #missing > 0 then
        return die("executor missing: " .. table.concat(missing, ", "))
    end
end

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

local G = getgenv()
G.__NSMW = G.__NSMW or {}

-- Reload replaces instead of stacking: the previous build is asked to take its
-- hooks and windows down first. Same idea as G.COLD inside the hub.
local prev = G.__NSMW[place.slug]
if prev and type(prev.unload) == "function" then pcall(prev.unload) end

if BASE == "" or BASE:sub(-1) ~= "/" then
    return die("BASE is not set — fill it after pushing the repo")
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
