-- Shared loader: detects the game, fetches its hub, and replaces any previous session.
local base = "https://raw.githubusercontent.com/88vt/nsmw-hub/main/"

local places = {
    [101348054552567] = "dance",
    [15234596844] = "bladeball",
    [13772394625] = "bladeball",
    [79389059854988] = "anime",
    [93978595733734] = "violencedistrict",
}

-- Matches all sub-places of multi-place experiences.
local universes = {
    [3647333358] = "evade",
    [6170143659] = "demonology",
    [9501409571] = "cursed",
    [10776692342] = "snipeanimals",
    [4777817887] = "bladeball",
    [6739698191] = "violencedistrict",
}

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local splashGui

local function make(className, props)
    local inst = Instance.new(className)
    for k, v in pairs(props) do if k ~= "Parent" then inst[k] = v end end
    if props.Parent then inst.Parent = props.Parent end
    return inst
end

local function splashText(parent, text, y, size, color)
    return make("TextLabel", {
        Parent = parent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y),
        Size = UDim2.new(0.9, 0, 0, size + 12), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
        Text = text, TextColor3 = color, TextSize = size, TextStrokeColor3 = Color3.new(), TextStrokeTransparency = 0.45,
    })
end

local function showSplash()
    local lp = Players.LocalPlayer
    local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    local gui = make("ScreenGui", { Name = "NSMW_Splash", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 100 })
    local bg = make("Frame", { Parent = gui, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0 })
    splashText(bg, "discord.gg/nsmw", 0.5, 26, Color3.fromRGB(255, 255, 255))
    splashText(bg, "loading ...", 0.56, 14, Color3.fromRGB(200, 200, 210))
    gui.Parent = pg
    splashGui = gui
    pcall(function() getgenv().__NSMW_SPLASH_AT = os.clock() end)
end

local function hideSplash()
    local gui = splashGui
    if not gui then return end
    splashGui = nil
    for _, d in ipairs(gui:GetDescendants()) do
        if d:IsA("TextLabel") then TweenService:Create(d, TweenInfo.new(0.3), { TextTransparency = 1 }):Play() end
    end
    task.delay(0.45, function() pcall(function() gui:Destroy() end) end)
end

local function die(msg)
    hideSplash()
    warn("[nsmw] " .. tostring(msg))
    return nil
end

local slug = places[game.PlaceId] or universes[game.GameId] or "universal"

do
    local missing = {}
    local function need(ok, name) if not ok then missing[#missing + 1] = name end end
    need(type(getgenv) == "function", "getgenv")
    need(type(loadstring) == "function", "loadstring")
    need(type(game.HttpGet) == "function", "HttpGet")
    if slug == "dance" then
        need(type(filtergc) == "function", "filtergc")
        need(type(debug) == "table" and type(debug.getupvalues) == "function", "debug.getupvalues")
    elseif slug == "evade" then
        need(type(debug) == "table" and type(debug.getupvalue) == "function", "debug.getupvalue")
    end
    if #missing > 0 then return die("executor missing: " .. table.concat(missing, ", ")) end
end

showSplash()

local env = getgenv()
env.__NSMW = env.__NSMW or {}

local prev = env.__NSMW[slug]
if prev and type(prev.unload) == "function" then pcall(prev.unload) end

local function fetch(path)
    local ok, body = pcall(function() return game:HttpGet(base .. path) end)
    if not ok or type(body) ~= "string" or #body < 64 then return nil, tostring(body) end
    return body
end

local src, err = fetch("games/" .. slug .. ".luau")
if not src then return die("download failed: " .. tostring(err)) end

local function loadModule(path, chunkName, envKey)
    local modSrc = fetch(path)
    if not modSrc then return end
    local modChunk = loadstring(modSrc, chunkName)
    if not modChunk then return end
    local okMod, mod = pcall(modChunk)
    if okMod and type(mod) == "table" then env[envKey] = mod end
end

loadModule("ui/lib.luau", "=nsmw-gui", "NSMW_GUI")

local chunk, parseErr = loadstring(src, "=" .. slug)
if not chunk then return die("parse failed: " .. tostring(parseErr)) end

local ok, result = xpcall(chunk, debug.traceback)
if not ok then return die("runtime: " .. tostring(result)) end
hideSplash()

local handle = {
    slug = slug,
    version = type(result) == "table" and result.version or tostring(result),
}

function handle.unload()
    if type(result) == "table" and type(result.unload) == "function" then pcall(result.unload) end
    if env.__NSMW and env.__NSMW[slug] == handle then env.__NSMW[slug] = nil end
end

env.__NSMW[slug] = handle
return handle
