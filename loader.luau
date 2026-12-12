--[[
    NSMW loader
    Detects the game, loads games/<slug>.luau, keeps one instance per game.
    Add a game: place id in PLACES + games/<slug>.luau next to this file.
]]

local BASE = "https://raw.githubusercontent.com/88vt/nsmw-hub/main/"
if BASE:sub(-1) ~= "/" then BASE = BASE .. "/" end  -- every fetch appends a path

local PLACES = {
    [101348054552567] = { slug = "dance",     name = "Dance Now!" },
    [15234596844]     = { slug = "bladeball", name = "Blade Ball" },
    [79389059854988]  = { slug = "anime",     name = "My Anime Mine" },
    [9872472334]      = { slug = "evade",     name = "Evade" },
    [10324347967]     = { slug = "evade",     name = "Evade (Social Space)" },
    [76864623342260]  = { slug = "cursed",    name = "Cursed Blade" },
}

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

-- Shown while the first fetch yields. PlayerGui, not CoreGui: the hub moves the
-- ImGui ScreenGui there for the same capability reason.
local splashGui

local function splashText(parent, text, y, size, color)
    local label = Instance.new("TextLabel")
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.Position = UDim2.fromScale(0.5, y)
    label.Size = UDim2.new(0.9, 0, 0, size + 12)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBold
    label.Text = text
    label.TextColor3 = color
    label.TextSize = size
    label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)  -- the game stays visible behind the text
    label.TextStrokeTransparency = 0.45
    label.Parent = parent
end

local function showSplash()
    local lp = Players.LocalPlayer
    local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    local gui = Instance.new("ScreenGui")
    gui.Name = "NSMW_Splash"
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 100
    splashText(gui, "discord.gg/nsmw", 0.5, 26, Color3.fromRGB(255, 255, 255))
    splashText(gui, "loading ...", 0.56, 14, Color3.fromRGB(200, 200, 210))
    gui.Parent = pg
    splashGui = gui
end

local function hideSplash()
    local gui = splashGui
    splashGui = nil
    if not gui then return end
    for _, d in ipairs(gui:GetDescendants()) do
        if d:IsA("TextLabel") then
            TweenService:Create(d, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
        end
    end
    task.delay(0.45, function() pcall(function() gui:Destroy() end) end)
end

local function die(msg)
    hideSplash()
    warn("[nsmw] " .. tostring(msg))
    return nil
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

-- Only what the selected hub actually calls: executors without filtergc still
-- run the hubs that do not touch it.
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
        need(type(debug) == "table" and type(debug.getupvalues) == "function", "debug.getupvalues")
    elseif place.slug == "evade" then
        need(type(debug) == "table" and type(debug.getupvalue) == "function", "debug.getupvalue")
    end
    if #missing > 0 then
        return die("executor missing: " .. table.concat(missing, ", "))
    end
end

showSplash()

local G = getgenv()
G.__NSMW = G.__NSMW or {}

-- A reload replaces the previous build instead of stacking on it.
local prev = G.__NSMW[place.slug]
if prev and type(prev.unload) == "function" then pcall(prev.unload) end

local function fetch(path)
    local ok, body = pcall(function() return game:HttpGet(BASE .. path) end)
    if not ok or type(body) ~= "string" or #body < 64 then
        return nil, tostring(body)
    end
    return body
end

local src, err = fetch("games/" .. place.slug .. ".luau")
if not src then return die("download failed: " .. tostring(err)) end

-- Shared window/About layout. Optional: a hub run directly fetches it itself,
-- and the copy cached by the previous load is good enough if this fails.
local uiSrc = fetch("ui/init.luau")
local uiChunk = uiSrc and loadstring(uiSrc, "=nsmw-ui")
local okUI, ui
if uiChunk then okUI, ui = pcall(uiChunk) end
if okUI and type(ui) == "table" then G.NSMW_UI = ui end

local chunk, parseErr = loadstring(src, "=" .. place.slug)
if not chunk then return die("parse failed: " .. tostring(parseErr)) end

local ok, result = xpcall(chunk, debug.traceback)
if not ok then return die("runtime: " .. tostring(result)) end
hideSplash()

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
