-- Window dimensions stay in logical pixels; narrow screens reflow before scaling.
local function layout(x, y, w, h, touch, zoom, collapsed)
    local gap = touch and 16 or 32
    local scale = math.min(math.max(zoom, touch and 1 or 0.6), math.max(0.1, (x - gap) / 304), math.max(0.1, (y - gap) / 236))
    local width = math.min(touch and 900 or w, math.floor((x - gap) / scale))
    local height = math.min(touch and 640 or h, math.floor((y - gap) / scale))
    local drawer = width < 780 or touch
    local inset = drawer and 0 or (collapsed and 60 or 198)
    return width, height, scale, drawer, inset, width - inset >= 600
end

local function popupBounds(w: number, h: number, x: number, y: number, fw: number, fh: number, wanted: number, sheet: boolean)
    if sheet then
        local height = math.min(wanted, h - 24)
        return 8, h - height - 8, w - 16, height
    end
    local width = math.min(w - 16, math.max(198, fw))
    local below, above = h - y - fh - 14, y - 14
    local up = below < wanted and above > below
    local height = math.min(wanted, math.max(0, up and above or below))
    return math.clamp(x + fw - width, 8, w - width - 8), up and y - height - 6 or y + fh + 6, width, height
end

local function rowHeight(mode, touch)
    if touch then return mode == "Comfortable" and 50 or 44 end
    return mode == "Compact" and 28 or mode == "Comfortable" and 38 or 32
end

local function toggleState(opts, saved)
    if opts.restore ~= false and type(saved) == "boolean" then return saved end
    return opts.default == true
end

local preferencePath = "NSMW_UI/preferences.json"
local preferences = {
    NSMW_UI_ToggleKey = "RightShift", NSMW_UI_Collapsed = false, NSMW_UI_Floating = false,
    NSMW_UI_Density = "Auto", UI_Bg = "Obsidian", UI_Accent = "White",
    UI_Scale = 100, UI_Alpha = 0, UI_Animation = "Smooth",
}

local function loadPreferences(flags, shared)
    local source = shared or flags
    for key, default in pairs(preferences) do
        local value = source[key]
        if key == "UI_Bg" then value = value or source.NSMW_UI_Theme end
        if type(value) ~= type(default) then value = default end
        -- Older configs stored scale as 0.75..1.25 and opacity as 0..0.4.
        if key == "UI_Scale" and value > 0 and value <= 1.5 then value = math.round(value * 100) end
        if key == "UI_Alpha" and value > 0 and value < 1 then value = math.round(value * 100) end
        flags[key] = value
    end
    flags.NSMW_UI_Theme = nil
    if flags.NSMW_UI_Tab == "UI Settings" or flags.NSMW_UI_Tab == "About" then flags.NSMW_UI_Tab = "Settings" end
end

local function splitConfig(flags, autosave)
    local data, shared = { __autosave = autosave }, {}
    for key, value in pairs(flags) do
        local t = type(value)
        if t == "boolean" or t == "number" or t == "string" then
            if preferences[key] ~= nil then shared[key] = value else data[key] = value end
        end
    end
    return data, shared
end

local function snapSlider(x, mn, mx, increment, rounding)
    local step = tonumber(increment)
    local digits = type(rounding) == "number" and math.clamp(math.floor(rounding),0,6) or (rounding == true and 0 or 1)
    if step and step > 0 then
        x = mn + math.round((x-mn)/step)*step
        digits = 6
    end
    local factor = 10^digits
    return math.clamp(math.round(x*factor)/factor,mn,mx)
end

local function assignShortcut(binds, bind, key, panelKey)
    if key and (key == panelKey or (binds[key] and binds[key] ~= bind)) then return false end
    if bind.key then binds[bind.key] = nil end
    bind.key = key
    if key then binds[key] = bind end
    return true
end

local function dock(pos, height)
    local right = pos.X.Scale > 0.5 or (pos.X.Scale == 0.5 and pos.X.Offset >= 0)
    local edge = math.max(0, height / 2 - 30)
    local y = (pos.Y.Scale - 0.5) * height + pos.Y.Offset
    return UDim2.new(right and 1 or 0, right and -30 or 30, 0.5, math.clamp(y, -edge, edge))
end

-- Standalone check: luau ui/lib.luau
if not game then
    for _, screen in ipairs({ {390, 844, true}, {844, 390, true}, {1280, 720, false}, {320, 568, true} }) do
        local x, y, touch = table.unpack(screen)
        local w, h, scale, drawer, inset, two = layout(x, y, 880, 554, touch, 1, false)
        assert(w * scale <= x and h * scale <= y and w >= 304 and h >= 236)
        assert(drawer == touch and (inset == 0) == touch and two == (x > y))
    end
    for _, x in ipairs({320, 375, 430, 600, 768, 1024, 1920}) do
        for _, zoom in ipairs({0.6, 1, 1.5}) do
            local w, h, sc, _, left, two = layout(x, 390, 880, 554, false, zoom, true)
            assert(left == (w < 780 and 0 or 60) and w * sc <= x and h * sc <= 390 and (not two or w - left >= 600))
        end
    end
    for _, sheet in ipairs({false, true}) do
        for _, y in ipairs({8, 120, 310}) do
            local x, top, w, h = popupBounds(360, 360, 230, y, 120, 40, 260, sheet)
            assert(x >= 8 and x + w <= 352 and top >= 8 and top + h <= 352)
            assert(sheet and top + h == 352 or not sheet and (top + h < y or top > y + 40))
        end
    end
    assert(rowHeight("Compact", true) >= 44 and rowHeight("Compact", false) < rowHeight("Auto", false))
    assert(not toggleState({restore=false}, true))
    assert(not toggleState({default=true}, false) and toggleState({}, true))
    assert(toggleState({default=true}, nil))
    local flags = { NSMW_UI_Theme = "Taro", NSMW_UI_ToggleKey = "F4", NSMW_UI_Tab = "About", feature__key = "H", NSMW_UI_Floating = true }
    loadPreferences(flags, nil)
    local data, shared = splitConfig(flags, true)
    assert(shared.UI_Bg == "Taro" and shared.NSMW_UI_Floating and not shared.feature__key)
    assert(data.feature__key == "H" and data.NSMW_UI_Tab == "Settings" and data.UI_Bg == nil)
    local legacy = { UI_Scale = 0.75, UI_Alpha = 0.4, UI_Bg = "Strawberry Milk" }
    loadPreferences(legacy, nil)
    assert(legacy.UI_Scale == 75 and legacy.UI_Alpha == 40 and legacy.UI_Bg == "Strawberry Milk")
    local current = { UI_Scale = 120, UI_Alpha = 15, UI_Bg = "Taro" }
    loadPreferences(current, nil)
    assert(current.UI_Scale == 120 and current.UI_Alpha == 15)
    local other = { NSMW_UI_ToggleKey = "Insert", UI_Bg = "Carbon", NSMW_UI_Tab = "Mine", NSMW_UI_Collapsed = true }
    loadPreferences(other, shared)
    assert(other.NSMW_UI_ToggleKey == "F4" and other.UI_Bg == "Taro" and not other.NSMW_UI_Collapsed)
    assert(other.NSMW_UI_Tab == "Mine" and other.feature__key == nil)
    assert(snapSlider(1.236,0.75,1.25,nil,2) == 1.24)
    assert(snapSlider(153.6,100,2000,nil,0) == 154)
    assert(snapSlider(21,12,48,2,true) == 22)
    local binds, a, b = {}, {}, {}
    assert(assignShortcut(binds,a,"J","F8") and assignShortcut(binds,b,"H","F8"))
    assert(not assignShortcut(binds,b,"J","F8") and binds.H == b and binds.J == a)
    assert(not assignShortcut(binds,a,"F8","F8") and binds.J == a)
    assert(assignShortcut(binds,a,"K","F8") and not binds.J and binds.K == a)
    assert(assignShortcut(binds,a,nil,"F8") and not binds.K and not a.key)
    return
end

if not game:IsLoaded() then game.Loaded:Wait() end

pcall(function()
    local old = getgenv().nsmwGuiRef
    if old and type(old.unload) == "function" and not old._unloaded then
        pcall(function() old:unload() end)
        task.wait(0.25)
    end
end)

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local lp = Players.LocalPlayer
local white, black = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local fn, fnb, fnk = Enum.Font.GothamMedium, Enum.Font.GothamBold, Enum.Font.GothamBlack
local builderSans = "rbxasset://fonts/families/BuilderSans.json"
local hasBuilderSans = pcall(function() return Font.new(builderSans, Enum.FontWeight.Bold) end)

local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end

local colors = {
    win = rgb(10, 10, 10), side = rgb(8, 8, 8), line = rgb(26, 26, 26),
    on = rgb(239, 239, 244), off = rgb(160, 161, 173), dim = rgb(178, 179, 190),
    field = rgb(20, 20, 20), fieldLine = rgb(44, 44, 44),
    checkLine = rgb(102, 103, 116), sel = rgb(22, 22, 22),
    swOff = rgb(60, 61, 70), text = rgb(248, 248, 248), faint = rgb(135, 136, 150),
}

local accents = {
    White = rgb(245, 245, 245), Red = rgb(240, 30, 30), Crimson = rgb(200, 16, 46),
    Rose = rgb(255, 70, 110), Orange = rgb(255, 122, 26), Amber = rgb(255, 170, 30),
    Gold = rgb(245, 190, 60), Lime = rgb(190, 240, 40), Green = rgb(70, 215, 120),
    Mint = rgb(60, 230, 170), Cyan = rgb(50, 205, 230), Sky = rgb(90, 180, 255),
    Blue = rgb(70, 140, 255), Purple = rgb(150, 95, 245), Magenta = rgb(230, 50, 200),
    Pink = rgb(240, 95, 190), Blush = rgb(255, 175, 202), Lilac = rgb(206, 181, 255), Seafoam = rgb(153, 231, 205),
}
local accentOrder = {
    "White", "Red", "Crimson", "Rose", "Orange", "Amber", "Gold", "Lime",
    "Green", "Mint", "Cyan", "Sky", "Blue", "Purple", "Magenta", "Pink",
    "Blush", "Lilac", "Seafoam",
}

local themes = {
    Obsidian      = { win = rgb(20, 20, 22), side = rgb(16, 16, 18), box = rgb(26, 26, 29), sel = rgb(39, 39, 44), line = rgb(43, 43, 48), field = rgb(33, 33, 36), acc = "White" },
    Carbon        = { win = rgb(22, 22, 26), side = rgb(16, 16, 19), box = rgb(29, 29, 34), sel = rgb(38, 38, 45), line = rgb(52, 52, 60), field = rgb(34, 34, 40), acc = "White" },
    Midnight      = { win = rgb(14, 20, 34), side = rgb(10, 15, 26), box = rgb(20, 28, 46), sel = rgb(28, 39, 64), line = rgb(44, 58, 88), field = rgb(25, 34, 56), acc = "Sky" },
    ["Rose Noir"] = { win = rgb(28, 15, 20), side = rgb(21, 11, 15), box = rgb(38, 21, 28), sel = rgb(52, 28, 38), line = rgb(72, 42, 54), field = rgb(45, 25, 33), acc = "Rose" },
    Forest        = { win = rgb(13, 24, 19), side = rgb(9, 18, 14),  box = rgb(19, 34, 27), sel = rgb(26, 46, 37), line = rgb(42, 68, 56), field = rgb(24, 40, 32), acc = "Mint" },
    Amethyst      = { win = rgb(22, 16, 36), side = rgb(16, 11, 27), box = rgb(31, 23, 49), sel = rgb(43, 32, 66), line = rgb(62, 46, 92), field = rgb(37, 28, 58), acc = "Purple" },
    Monochrome    = { win = rgb(18, 18, 18), side = rgb(13, 13, 13), box = rgb(25, 25, 25), sel = rgb(36, 36, 36), line = rgb(54, 54, 54), field = rgb(30, 30, 30), acc = "White" },
    ["Strawberry Milk"] = { win = rgb(39, 26, 34), side = rgb(32, 21, 28), box = rgb(50, 34, 43), sel = rgb(80, 48, 62), line = rgb(88, 59, 72), field = rgb(62, 42, 53), acc = "Blush" },
    Taro = { win = rgb(32, 28, 45), side = rgb(25, 22, 36), box = rgb(43, 38, 59), sel = rgb(67, 55, 94), line = rgb(77, 67, 99), field = rgb(53, 46, 72), acc = "Lilac" },
    ["Mint Choco"] = { win = rgb(31, 26, 24), side = rgb(25, 21, 20), box = rgb(43, 36, 33), sel = rgb(43, 65, 57), line = rgb(78, 66, 60), field = rgb(54, 46, 41), acc = "Seafoam" },
}
local themeAlias = { Default = "Obsidian", Black = "Obsidian", Dark = "Carbon", Graphite = "Carbon", Navy = "Midnight", Wine = "Rose Noir", Purple = "Amethyst" }
local themeOrder = { "Obsidian", "Carbon", "Midnight", "Rose Noir", "Forest", "Amethyst", "Monochrome", "Strawberry Milk", "Taro", "Mint Choco" }
local animOrder = { "Smooth", "Fast", "Slow", "Off" }

local groupIcons = {
    { "spam", "flame" }, { "clash", "flame" }, { "forge", "flame" }, { "furnace", "flame" },
    { "target", "target" }, { "aim", "target" }, { "snipe", "target" }, { "farm", "target" },
    { "ghost", "ghost" }, { "evidence", "scroll" }, { "quest", "scroll" }, { "task", "scroll" },
    { "loot", "bag" }, { "bag", "bag" }, { "inventory", "bag" }, { "pickup", "bag" }, { "sell", "bag" },
    { "live", "chart" }, { "stat", "chart" }, { "session", "chart" }, { "meter", "chart" }, { "network", "chart" }, { "income", "chart" },
    { "mail", "mail" }, { "reward", "mail" }, { "code", "mail" }, { "discord", "mail" }, { "webhook", "mail" },
    { "rare", "target" }, { "alert", "bolt" },
    { "info", "info" }, { "status", "info" }, { "about", "info" }, { "note", "info" },
    { "protect", "shield" }, { "anti", "shield" }, { "safe", "shield" }, { "gear", "shield" },
    { "key", "key" }, { "bind", "key" }, { "parry", "combat" }, { "combat", "combat" },
    { "esp", "visual" }, { "visual", "visual" }, { "camera", "visual" },
    { "song", "songs" }, { "music", "songs" }, { "sound", "songs" },
    { "skin", "cosmetics" }, { "sword", "cosmetics" }, { "emote", "cosmetics" },
    { "avatar", "player" }, { "player", "player" }, { "move", "player" },
    { "world", "world" }, { "map", "world" }, { "sky", "world" },
    { "config", "config" }, { "setting", "config" }, { "theme", "config" }, { "ui", "config" },
}

local assets = {
    bolt_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAACn0lEQVR42u2bPWgUQRiGny85/yrTKAaMCWhjrQkYkRDtFUEEUUQiFoEgImKVzsJGEIJB0EKwsdCIlURBECxELoggoiARNfEUIUIwcubvXgsPPM/TbPaOcXdm33pmb59v5ntnbr5ZyJQpU6aESNKJkOF3SPoaKvwGSZOSiiHCr5D0SD81E2IAruiXpkOD79fv+hISfLek2aoAfA4FvlXSB/2pjyHAr5L0RLU1GUIArurveuc7/ID+rTehmV61Xrt+ryZXpgfcAlYu0XTRuwBIWg3cAVojNF/wcQZcAroitl30Le9Panl66hP8zgimV628FykgqQ24HcH0/DPBsumNAOtjdPdiFRgGOmP2TXcAJJ0C+up4hPNl0BoI3wvcB3J1POYVcLEBr/PezEadBUDSJmAMWJeABWgG6Daz505SoML0kgBfAg5HhW/U1L+m5Ois683O6QTBX3dqgpJ2A/fqNL1G6THQa2azTgIgqR3IJyTvC0CnmRWc7AMkrUmQ6RWBfXHh464Cl4FtSfi/BRwzszGXpncmQaY36Nrx90iaTwj8TUnmdCssaTvQ0oDfHAK21tE/D/SYWTGtByUTdYx8QdLGtJfCF2LCFyV1QbqPyTbHhC9JOpTaukCF2mP2O2dmNyD9B6V9MUZ/RFJTqitDdcyAZ8BRMyv5EoCOZbT9BOw1s2+prw3GmAHfgf1mNgF+VYreRsz74+BfeTwXcSt9Hvy8H9ARAf6upGZfA9CzBPwLSWvx8YJEhBVgquz40yEGYB44YGbj/2NmNiVgCRwws4fg//W4BzXy/gKEczV2vAp+1FvHrwHfLGmuAv6lpJaQRr+tAn5K0hYI61r8rjL8XLmiRGgBOFIOQD+E+U3QoKQhCPeLsIOScmTKlClTwvQD8AMdTGh2um8AAAAASUVORK5CYII=",
    combat_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAABmUlEQVR42u2asUqCURiGvyNIYyFBU0NLg9QtdA8tDZHdQIMtYRcSDQ2utegWBY2F2BYRRTS1ObuF4tOQgskv5zeSOue8z6rL837ff/6Xo2ZCCCGEEEIIESjAKlAF6ilJl4B94AYY8MVx7NIOqADXQJ/vDIC12OVPmM5dyvIABynL94CVVOUBrmKVPyUflVQnD3AGFCQveclLXvKSl/yfS63PoeScAi4E+Z1hJ6+lOPmR/IhaSvIFoJVxOVGNfu3H5BaBdoZILZnTfhjCfcYmHEY7+ZwhkIR8jschqZIzSwhxyY+FsAx0k1j7DPki0Axh8oV5yJvZhZlte7767JwbxDj5xpSJd31lKea1bwzPhKllKXb5Yp7GGLV83tock3xzUt7TGHt57xP+Q8k5AurAa97Je8pSH9gLQX4TePe835s++YkQWsBuKOv++Fvy4/cJoTzvWx75N2AhtHNslvR9v7/fOuc+Yg7gxfP5k1n8/8y6nLL+HaCUQgBLwPmE/AOwEaqT+2EQZTMrm1nHzNrOub4JIYQQQggRFJ/x+kfTNnXXXgAAAABJRU5ErkJggg==",
    config_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAERklEQVR42u2bT2hcVRTGf2dSIW4ErdokxrqR1FasLRGtFgVBi4jWIBaKtOCilBpQpI2gdaGLrqpEqyK6UBBUKkEUhCKKCJXaBioY0mADiiapaet/BLUJnXwucoNDSGbm3jkzedOZD2bzmPfOPd8999x7vvMeNNFEE01kDJJ6JHU1qvN79D++l3RA0l2SLqqHwbdK2i1pQFJHwv19WhyHs+x4TtKWMGNz+EPSzohnPKbi+EfSsiw6v1HSiSIDPyhpeYln7JI0o9JYk0UC9pcx8DOSNi9y/yOS8ioPD3uP3yOk8mX8ZwXwkaR3gDGgM1zrBK4HcmXauhF4rx4JADBge4W21nlHQM7hGTM1XHHrs0hAvoYEXCFpZSNHAMDnklY3agQAXAsck3RfVpLg5Uuw+14CfCjpZeDncK0lXC/Ex2Z2pFRmruQMcDdwyInIauAkcIOZnXdfAqFaez/DzgNcB2xzj4CQiT8FVtVBgTkOrDKzc9EESGoBrgmnte7wuwloq7Mqe4+Z9ZedBIPjXwRnL74AZIZbo5aApNuBatXfeeAoMAj8FK51AreEgeac7f0eEuGkd4UXi3OS+iWtKGK3TdJLkqYc7W5NSXKjzs5PSOqOsL9W0g8Odj9I2t6cnf9RUlvCONoljVVgd7KUELPYOWC14/qbAjab2ZnYG83sNNADTKfs1MAOM/st9ZCz12n2+x0UpwMJdt/2kLr6KnT+fLGEF7kU8pG291VcDZrZC8CjIZxS8JWZna2UgLAUjkXe1u5SDpvZ60BvIgmDjrkkloAONz0gkLAjQfiYdCRgckkioICEt4Dh2Oh1JCD2WWsl9XorQqerFYaeM1pA2KuSdnkSEBuGGxwJuC0xal6T9AROHaB9kVtRPuUEuIDdjoRtcD76PCLgauIF16ccuH/aoUJ8XtLeSmbh3jKbl/MxJWldBXa7JU071iUPpAxieSgsUjEmqT0x9MedC7OuFAIOOhgek7Q+cuYnnJ0/meL8VscBTIXCpr3ErL/iHPZz2B91wAivuAwDlzlLVDPhaDsITBQk2A1BFvOWxOZwh5l9GUPAAPDQBSCI/gscB+40s3xMa+xoHRLwJzACfB1+I8CwmU1Hn7EltQKjwMo6cHwU2GRm43h1h0Mn5dk6cP4v4MEU58vtDA0x2xnKIvJBczxUtTJT0kbg/gVYn0soVwKPL1GT9EUz20013w8I/fUjJUj6hNlO8aU1JuAXMvCGCGb2GXAz8G2NCWjJBAGBhO+AexqWgEDCOHC2hgTkMkVAwFA9EVCNzP0NsCmiLhgBToXIOcXsCxnbyhRCl2WRgKGI/l2vmb2xwK7yLvAmcNUSRHDFGt6aMkrTmVKKbRBiimkRJ8IZJXMEtEj6uwQBT0Y8b4ukX+e9a7AznFLJ6hckh1MU2hJCyUD4HKeVOvh2KBdkreckHS9w/hlozC/BuiT10EQTTTSRMfwHpS6vNyUCb1kAAAAASUVORK5CYII=",
    cosmetics_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAACjklEQVR42u2aO4hTQRSGz8RlNa6PRXYVsbAVcRUfCFtpY7ft2mi1NkYr7exsFEEbHwtrbeejF1RioYgKYpHEVlgkmiisoPjIymcTNcQkdyYzd7mP89VzZs75c878Q7giiqIoiqIoirLiANPAdF6LLwAvgFfAqjwKUOIfJ/NW/Cag2SHAJ2AiTwLc5H8W8lL8PmC5hwC/gIN5uPie0Z+XQCHLApwgmrmsFr8BqFsI8AEYz6IA17HnWhISPgDMBNprF9ByEGAZ2BPo7CPA3mECJ9qJlDwTMMBj3HkCGM+z54CfwOSwGzTayVwd9nYGjjM8xzxEP//nTvFRsPOXuwOscYxfD7zzEOA9sNHxzFHgVsceZR8B5rsSeuryZAWu4M9lh/PGgXJX/A0fAU73SKgKbLeI3dmeP19awJTFeduA1z3iT/kIcLhPUnVgf0TsfcLxKOKs3cBin9hDPgJMDEjqSz+bBI4SntkBNvd5QNykr482Ivy61LV+LfA2BgEWgbE+Ntf3VRniIWHj4X9tErhIfFzoYXODKIcQYN4yudvtF9/3GAX4AUx12dwgIh1gxEKDqqVWsyIyIyKrY3yhj4rIcxEpWq6vRS0ohNikg6LEj8sZ1ZUWIGn4d4AxpiEizRQW/9EY0wzRAWntgorNokKoWUog1ZAC1LI4/9oB2gGWAqTQCawcwKUD0tYFFduFhdAzlab5z3IH1FQAHYHAAqTICawdwLUD0jIGFZfFI46bPxCRdQkX4KEoimJ9uYvbP8RjInJJRHYktJ43InLOGPNVYvpo4izJ54xLTa42uDkFXb0lTgEyh6sArRTU1IpTgHsispTg4pdE5G5sLtC+CIsisjWhAtSNMd/U3BVFUSz5DVXTfWHVcjyiAAAAAElFTkSuQmCC",
    key_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAC+UlEQVR42u2aO2gUURSG/xtiYuITH4VGRcRCMCiKWMQIotEmahEQtdDSwgixE2xsIioqiI2NlUWMgiBio4ZACCZYChIFA9oYMGkENY9N3M8is7CE7Myd7Ozu7Mz9u92998z5/pk5586dlZycnJwSJKAxzfBXgW/A9rTCZ5lXukxYAE+qTCgAnw4TAuCTbQLQZQEPMAkcSeOZz8G3OXgHn657HuBRWs98vq6lGT4ZJhQJX90mRARfnSaELHg2ygIXktjq2oHXFmM/AhsS2eeB+gATkgufN7eQCVUDH+ae7y4QowF4WzZ4oAZoAe4Aw8BPIAP8Ab4AA95vLUBNhNV+DjhXIFbuSigdPFAHXAHGQiT9A+gElkVU7TNAh8+VsL5U8G3AaBHt6CtwNKI+X/BKKBX8Jc/5YjUHvIqoz/eWC/4W5dck0O1j+ouFt1Sp4C9WCD7X5zsWMaFs8HuB6UrB5+XRnpdHeeC9A7+rNHxeLh1Ab9Twxgf+hKQ3lnFmJQ1KGvE+75Z0WFJtiFymJJ02xvTFZXX20vKsPQWaFpm/BXgWojPEZw8PaAT+WiR+2yLWXYs4U0BDnAw4ZZH0IGAsl8xDFvFOVoK10Bp9v8Xcm8YYAouMMVlJ3Rbx9sXJgK0B8zKS+kMcp88rlH7aFicDVgTMmzDGZKxbzfzY8YBhK+NkwEzAvNVLONaagN+n42TARMC8VUBziKK6x+IMj8fJgBGLuZdDHKfTYsyIFJ822GTxuDoLHLOIddxb6PjpH7Apbvt0Hyx692/gjE+Ms96YIA1XitNvrd4j6aBF5X4ODErqlfTJ+75Z0nlJrZZ59FTKAL+HoTpJnyXtKHEO3yXtMsbMxKkI5nr3jTLkcL1S8La14HEJn/+fSPF/abHc2/ePWkNAvVQdLyzXRbw7NABslKrrlXUt8LDI7ews8AColar3XxsHgP4lwL8HDknJ+eNSK3A/4E3RKHAvzuAmIjM2S9opaa331S9Jo8aYMTk5OTk5OTk5OTnFUv8BvkYOMymmpz4AAAAASUVORK5CYII=",
    player_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAACoUlEQVR42u2azUvUQRzGP6NRUJZSuJSuudoLFHkqykt06JKWq1DUvxCE9nIPqv+gY4cguvQCHQo7Rtc6dOtYa6DY2yKpkIdcnw6OYIdqW2d2f1+bD/xOC7P7PDPfme88v4VEIpFIJBL/K66eXyZpNzAMnAYKQN5/NAV8AMaBp865yXXlsqROSXckLervVCQ9llRYL+JHJM3r35mTVLQu/rKf0VqpSBqzPPNrEb/ahKI18fkal/2fyqEjxm9tiuTBLaAl4HhbgZsmjkF/1JWA5sBDV4CCc24q6ytgJIJ4/JjDFkpgIOL2MmjBgL0RDdhjwYCdEQ3otHIKxGLJggHTEQ2YtmBAKaIBJQsGPI9owLiFRqgLmIjQCywCPZlvhHyYcS/C7N8NLT52ADIX8DI0K2mXtRvhQJUJUDXX4SGrmcBYgEBk1HoqVKyxHGYlnYH1kQu2S7ot6UeVs36/XjVf71g8vyoW7+HXWLzke4hnZnb7RIL0aqzK2m8G+oBjPjDpBbb5B2DOP++Bd8Br4K1zrmJ5598k6ZykR2s4Bh9IOitpoyXhbZJuSPoUsBX+KOm6pNYsC2+SdEnSV8Xji6SLklzWxHdLeqn68cJfuzMhvl/SZ9WfsqTjjRY/KGlBjWNB0qlGiT/ZYPErfJd0oq59gKRu4A2wIyPb0AxwxDk3ET0Sk7QBeJIh8QDbgYe+4YqeCV4FDmfwJD4KjEYtAUk5f23dktF2ZB7odc6VY62AaxkWD8t/pLgSZQVI2szyq6lWss03oMM5txB6BYwYEA/QBgzFKIHzhi6jF4KWgD9eyt5dC8wA7c65pVAroM+Q+JW+4FDIEjhoMJM5ENKAfQYN2B/SgJxBA3IhDWgxaEBLyFOgH+gyZsCkc+4ViUQikUj8lp9QNDNpShg5vgAAAABJRU5ErkJggg==",
    shield_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAChUlEQVR42u2bTWtTQRSG31MRFO1OUbAVIQp1JxSE4sfKrSs/KOhGJCKia/+AUn+CERfuBHGndaMiVEGEbirYhaUGEj+gO41pUZs8bkYQoZB779xkJs67CyRwn2fOuUlmzpVSUlJSBhRgFBj936BHgKNADWgBa8AD4CSwaZjBx4HrwDIbpwncAvYPC/RW4AzwFOiSLfPApShbBJh0Jf6N4vnTIicACxl6zJX4EuWl4VqkEgr0Flfij4B1+pcO8Mq1yPbYS7xoVou0iGWA3iPpvKSLkg4E2okNSfcl1cys7nPFZ1zZxZIOMNML20iPDioZ3htCRtw1exMwtEkCkoAkIAlIApKAJCAJSAKSgCQgCUgCkoCN8zNCth8+BaxGKKDtU0ArQgEtnwKaEQpo+BRQj1BA3aeAxQgFLHo7F3AHDiuSdkQCv2Jmu7xVgJkh6U1Eq/+6jB9CjyMSMKuSjsaaWT4zoHQljZnZF68VYGafJL2IYPWf9Qqf579ALQIBt1XG6bBrg82S3kvaFyj8sqQJM1svpQLM7JekmwGv/o0s8MpzQ3NVsCDpYGDw7yQdyiog836Aq4LLkggIHknXssLn3hAxszlJ9wIScNfMcn1DWYGpkW2S5iVNDBh+SdKkmbX6uiVmZm1J071uPJSU75JO54UvvCdoZguSzkrqDAC+I+mcmb0NYV6wmmMUtugQ1AUFNila7dMkWXjwf0k4BbRLhF8DphX4oPQU8LkE+I/AYUUyLb4TeOIR/jmwWxE+GXK14DzxV+AKEO8JFrAXeJgRvOsGoMel4Xlk5gjwsgf4OWBKGt5nh467+0Pnn6+2WeBYv6/HBiiiIqnqXt4xsw9KSUlJ6XN+A7GmTcDb6nGQAAAAAElFTkSuQmCC",
    songs_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAACu0lEQVR42u2bzUtUURjGf6/ezAhDCApchGMfFAUpVkYaQbUJolWuqj+hNhJIUVBEqzbtahEthCDbJe0sQ5QWCrUIRYgxiCglxDaRkT4t5i7uYgRn5p7bvXfOb3mZ8555nvP9BR6Px+Px5ApJrZIO1ZPgNkn9kh5Kmpa0Kml4I2mDjAruAPqAXuAs0FFtrCADYgPgcETwaWB7XPGDFApuAXoigvuAZlf5BWlovxGhvUAX0JBU/kHCYhuB/RHBJ4H2/1kAQQKiT4VCe4ETwLY0NbkkasDbNHeyDdQ53gBvgDfAG5BVloFXwCAwmdu1QIQFYAqYAEaB92a2Fs41uvNowLeI2ElgxsyUu7VAhGJE7LiZfc7dWiDCKvAhFDsBjJnZj7xOhctxycye1/MosOaHQW+AN8Ab4A3wBngDvAFs8HBE0mVJI5IWVWJVUlHSE6CQ55OhY8AQsK9M4RVqEZ96AyRdAF4ATXXXBCR1AsMuxafWAEkGPAU212sneA7ozNxyWNIWSie5K2b2q4ZQFzOzHyCpAFwFzgN7AAu/zwMjVYbtTr0B4UnvLeAGsKnMTwrAtSrD74yjQjozILy18Qzod1Qwf2KI8dNlJ3jfoXiAuRhifHJigKQuYMBx03wdQ4w3rmrA9QSGzyHgdw3pp81sOnYDJDWFvb1TzOwr8KCGzm/A1URoN9CS0Ah1BxirIt1tMxt3ZcAOEtoWN7O/YW17WUHMQTO753KO3qN4OFNhvlckza0Ta03SqKQjVTW3Cv9IK7BUaboy7DKzLxXm3UDpDuFxoC2cK8wDE2ZWTHKl9q7G0p8l41tij2vM8xFk+2p6o6SpKkt/JhxKyboJ7ZIWKhS/JOkA5OeRwl5JsxsUX8zlCw5JzZJuSvq+jvBFSXclbU2rBovxUcNR4CClxwzLwMdwTr6Cx+PxeNLJP9N0Tj9Qk2pJAAAAAElFTkSuQmCC",
    visual_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAADWklEQVR42u2aS4hPURzHv+dPeVuJZoyVlMGCoUwzkTAmj7BTmCSxYCulkLAgsvSW8liIMPJKsptsvQeDDUmeeStjPhZzZXP/f/fe3713rpxP3c3539/r3PM/53d+50gej8fj8Xg8Ho/H8x/i8jIEjJJUK2mkpBGSBkgaHPz8UdIXSc8kPZHU7pzr+Kc7ABgqaaGkuZIaJA2JqeK1pBuSLkhqdc69KvxwAnoBC4ArQCfp0QlcBuYDvYoa+DLgCdnTAbQUpiOAacA98ucOMLUnAx8EHAG66Dm6gMPAoLyDnwQ8pjh0ABPzCn4R8IXi8Q1oyTr49UYnvwJngeVAPVATPPVB27ngHctfYl1WwW8zOPYD2AtURbBTBewPZJKyOe3gVxmceQvMSGBzKvDKYHdNWsHPNyQ1b4HRBtu1wDvDqJtrDX4i8NngwPQUPkCT4QN8AiYkNdzHmODsqaB7NnACuB08x4HmCu8fMPjRDvRL0gG7jLN9VYjOAcCZCnKngf4hctXBMpeUHXGDbwR+GgyeLaP3TATZU2VkW42bqfo4HXDDuN4vLzPso9IcIr/C6FNbWKylsElHUr1x7roX0hYnS2uJqDMODWHLcSnkxQ0prJ4vQtrGxZAfF1FnXDZG6YCsKk1dcaahvKpXYR2wNQW91cYhfDeizrhs+WsHOOeuBbU4C2ND2o7FkD8aUWcc2pxz16OuAg3Gmt65MnpPR5A9WUb2vHEZnBw3F9iZQSLUHzhVKfgyidBwYyK0PWkqfNdgdF8F3c3AMeBW8BwNlt9y7x82+HEf6Jt0P1Bn3AzNTGEz1GzcDI23OjDP4MA7oNZgewzw3vABZqdVE1hpGIIfgHkJbM4y1AIAVqddFdpknIUPANUR7AwHDhlXoY2ZnA0CKyXtkdQ7YT9+l3RVUqukdknPg/YaSWMkLZDUJKlv0u8kaa1zbneWleGmYFgXsSy+NK+zgbrgMKIoPALq8j4dGggcLMDR2H5gYE+eEU4J6np5cxNoLMoJcQlYAjzMIfAHwGKgJBXvnkApSJwuZnBB4gIwJ+3As7wiMyRY1uZIapQ0LKaKl5LaJF2SdN459+ZfvyQ1Un8uSdWo+4LU73P9T+q+KPVM0lNJ951zT+XxeDwej8fj8Xg8nmz4Bbwx1tw5v8jjAAAAAElFTkSuQmCC",
    world_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAMAAACdt4HsAAADAFBMVEUAAAD///////////////////////////////8AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABrTFkDAAABAHRSTlMA/WoLjTDUTq8AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAa2FrhQAAAX5JREFUeNrtV90agyAITX7U93/ifbksBMuSbVfjLgQ8HFBpWf7yTcEERDkTQcIJZ4pBSKRHQZBCRwhd7rdDYAoXksb+WebNSIQs+cgDELybEq/fEAIU/Z5W5Ev/agZ4fL89EOoaj/0rWVjwRFTk8sD/ALl5kE7wJMJ7P0ETG9AbxREv+Bc0rwFhTT0bo16ApP1T2Qvb8m8ROv2ABtxqCqWScsctUZsEaX0tISvauCW2BZBUxFipkPbQhUA6gRIRqkOzEjsQ0NSXd0Spu6QgFKO4aKDYYpH1VYUgo8pHxKgrn2wO0YAS/ZI1OgxdTTYaEvBQw2s0yaTJQgPmAIHO2ChEETplsBsWkARCpOZs1fTxQyFNylPJnwzgTsFN4nUZYVxGdyO5W9l9mPzHeeJC4c9eac8vVehe6zB/rW/dzNMPi/9p6z+u4f7jWs/0/PN+a8CIFwPGnRHn5pA0PWT5xzz/oNkfdUFcmXk8bzuHbf+4fx4C0PXLw/jbn66/PJEXOz4MfSufmr4AAAAASUVORK5CYII=",
    target_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAATESURBVHhe7ZotUBwxFMeRyEokEolEIpFIJBJZ1anEIZGoDqqDRDJVyE4VshKJRFSgDvr77769ud2X7Ndld4+7+81kcpf3kveSTbL52J0tW7ZsmYKPj48v7+/vd4QXwj3/D0y0GVDpByo9h//PJtoMqPCb1X2RfROvP1bhKtsGMPH6YxWust4NwLg/oZKXxLd5fcvMZrNfRJKfEX+xbJ8XVYJwToX0unvldyfI80D4ys/P1TNweFeO96l0DMq6IdozE6sLjp4RnnO300K5enVeEnbN3OqAU1rZlRY3Q4Gdv0SrMyzkjDnVCHpPhNgk+APZo/2tBT0Nr2NzYTrkhDkTxSp9wc/5GM4ljuypEqs3aSjV9ijkb9LLCpwCfNCTj1Ye2XPMQVOp4ro1aWrgp1zsQaZGODL18cC2nlK02yO7IopOVrmWIzquKU9vldD+QbZeiMadEzAa7J5yktDYLdEpPVXlI6qd3dE5IgR7nJU3ztsBYxrPDqtEq4lJekVllI/QaiyjHh12pF+b2nBgR4scdTlH20oUkGWXcEzotOxVHmy54WBpww4FjGhp6iD9ylRGAXuxXnhvKumh/D1r5RKkjTf+FlBlcw8ch6aSllirw6mpjAp2DyMP5NZU0kLBbuYn7cnEk4D9a3NlDmmvJk4H5Wryc60N56YyCdg/yN1wpF0mU+BpXq5j8oMLHozbfapnmDgNFKj9eAnSHk3cC4o4JOg1uNSkhR9adZYgLe3QpEA345LWq5XJ6rbO/P9N1OtyhHyud1Lei4m7Qd7ixqZ2h1cFfa3mWt3woBfc8pKuvUXt6xT5sP6htNShBvlrb3iQH5lqjNpX6tD+yUBopu9K3a4utpYouDTVIEP7JwPRvXcbzMFoN0auo/E6al+rQ/unMdZ4whNDhRNqN0SoaT0RPDQ152pPfpEP6l8GusUubR5ms9kf4hKk/SRa1Gu1JsAJ7etLO8rWzgHqJf/I9424BL79I1r0TaH/mgUj7iCTtDsTd4bsms21s9RNkOLeZ/6WvwRpaa/bKdBNXqSlX3P3AD/ca5W0tNtiytzPi3ZMejSNfV2/hUi/R6FV3QxM2o2JJwH7oe6vyTT9HoVCdS0VYpgDiAawq3nEHc+RttQeJQpla/PiwOBwx1A1YNedBQjSL0wlPaqs2SlBeqcD0WXBZOw0SGuM4Y7nKDzWC7Q4GeVTN+zobDJ2Az388RzGY11PTrWafKSHfufvBNHTSlJbZwfp4xzPYUtPIHY3oEZosyWungc0LlxQU6PFKq/hMEoPzMCglrNuDArSXwknphokkje6S0OmMR/r9mL8k2kc0sdMUZBrqASXuLmGwzUAaVroaLkcbGzju6mPj4znPoTBcU2OWj+UGiITeuYNwG+N9QtCcKgVIB/mDqAL+HHa8IQy0NGHElq5aWfmQKYepa/Kgq/aANM9+So40zRGk4EdNfYkt1G14JTeDm2fXi8oX/uRSZbercFJvSFafezUFsrTemHU1ebS4LfmhqV6BPmLD6xGv31OhpzX0yNkK7+sZhGQ62hMn8iq0r1PiVaevLqO+HH1umEVrrJtABOvP1bhKpvTAExypfNFTX5En3em7wqV7fWd4FqhJ66GIEz+lcmWzWRn5z9tqoj3IvF91gAAAABJRU5ErkJggg==",
    bag_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAALfSURBVHhe7Zshc+MwEEYDAwMLCwMDDxYGFhYWHiwMLAsMLCy8n3CwMPBgYGDhwTKnb6NvOmfJadNYsZSbfTMaO1p59e3aluWxMnIcx3Gc4djtdlPKommaF8of9ndsN/q95OdMTf8vCOzagrSAv4J2W8pch14+xHRLQH9DeN/iUS4uFwJfKZiT0FUzkbvLAvFPIYx+4MfGirHcXgYIvtmr74CA3ii/2F1Qbth/sGRRPrtNLud2QOyYYDZBdxvqbYD7oaYtMNtAuQ4t21D/xmaqpnWDUDuzCQTxm82n9zN2S17nrUP9i5rVCzonOlstqHtlc6VmX0L7/Rwhhvq6H48IvJPWmHs1OQraz8JhbfC/UpM6QeCztH5gZ1Pmb8Fxya1A3VbmOkFg1+B30gjOcbfh8DYyl4dg55Ql5agpbm7od01ZUe4kaRjoe2qdBxl1gB57oep8vGaFvu7pKBnlK2IhqfnBuZ35moPfg8bz3BI4ruqyPwQ6bc6R9wUKh50jsl0RFHvjM7vN/wcp9Dln+6hgu8h7KyjIFhY8m2s1KQL928wzefRSt1aTPOCwa2paxRsa2pLZp05Ovlfo4LYNnVQxL0fKJChKyHd1ymFM0cv/X6QnxhMgc3/kMMYTIHNxpCfGEyBzf+QwxhMgc3GkJ8YTIHN/5DDGEyBzcaQnxhMgc3/kMMYTIHNxpCfGEyBzf+QwxhMgc3GkJ8YTIHN/5DDGEyBzcaQnxhMgc3/kMMYTIHNxpCfGEyBzf+Qwpop1vegYBzkJ+RLQNM1WTj+g7kHmoiDFvhd2ke8DKcHawsYW1FWxgvOAto3MecDhT/luQb0tUynyiYzuZ/SdLMoyrF7N8oBP+wp76FN0VaDTPozmH59wfGgNYFWgcynJ+cF5lhXg5wJ9thz3vOMSHdhfXk75A8RZsTPPZphBmY6u7GqgdK4KHwr6f6XYU6DcnITObYFCso5ngHL04mvHcZyU0egdRgqTsWIf8o4AAAAASUVORK5CYII=",
    ghost_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAQlSURBVHhe7ZorUORAEIaRyJNIJBKJRCKRSCTyJBKHRCKRJ5FI5EkkEolE4tj7/s2/W5d5ZDebSQJV81VNJTvd09PTmUc2M3uVSqVSqUzD19fX2WKxuOH6QHomvfB7wfXNvx8tv+D6y8V+LmoE6ZIG/SF9cN8LyjyRfnN7aJM/Axzel+O7NDoHtu65HLiK7wuOXpDeGrfLgt1PLjekfVf3fcCpXzj4JEfHhnpeuXyfYSFn7NRG0HshPXCryU7j+5R06d93pGfuN4KehtepXZgPOWFnsiBXo6+43WoMo6fepKHU2aOQf0rPxaYHH/Tks41HpuVtkIOYUYCXy2UKZArCidWng7r1lLLdHtktl2KTFfa0qmgSjCD/ncu0cwKVJrunnCSN0i2xe0JK9jjy1UumWR2oTOM5gnw9oVEnJuxnhx35d1YbD+rRS466XAT5k0xIVKV5IRoOzht3KFCJlq4I8m+tMgnUl+uFj1YpD/YPHOUW5E03/v5DjW08iDi2SllyUYdzq0wK9R5nHsiDVcqC4WjmJ+/F4lmg/ju7soa8D4vLgV1NflG04dIqs0D9R40bEWVXIwyeN3YjZv9wwYOJ/n2qZ1hcBgzq/3gL8p4tzoKanpD+8PSamPqUww+9dbYgr+zQxGA045LXGWXkrSVzk/6KvuVQiXonZd4tLgMG/9r2GjlqcQTi5NikzJlVkqDSuxxi9ZQIi8uAA6mvPNnlD/3cknljlSS7lEN22KhElHsrtMGQ7PhElnwq0LlqIO9dDtl+oxIxegA6K+Bptt4b+K1htPGNcZdyjWbEvAEQ7tKrz19bvy73LYdOivkDMBX2J6QGwOLh2GBIDYDFs2N/QmoALB6ODYbUAFg8O/YnpAbA4uHYYEgNgMWzY39CagAsHo4NhtQAWDw79iekBsDi4dhgSKsCfmvn6J70SnokFdm3x+4RtnTSTOcNdLrkyKI1cibBdAFQY0nRpqkd3unTOeX0pecaG639CP0mtTZiLQqZJgA4kz28IJApML22zyijgHaeO0KuXaHlx5ImJ2L0ACy7pu83gq4+dXWeE0KukyfRdlcOdPW57KD5FTFuAKg8eU6gC8p8kJKf08k/29FmrszoPSAJDmWHwwp09OSWkxlXTZ65re4129gNmD4Abpi6pM4Idz5NNYikg9Objtmp4dckbdBuPeRg2gDgXGsLiyyNZ60CO0N5zRutZY+8K9I2vWGaAOCMxnX2fBAyje2tTpKukE0u2c0Q5MllN6BcAKgsGXE3LHoxCUFH3TfaxU2BnnrNxlOl6KiHdR2tLRqAqCLyNB57veSgr2MtmiciyH8ndW6epqBManu87CkRbMrx5WSlKym7M7wNmGm94XE/6GQpZc+xsRwSskvqHcitwPDJEEdDStvD1vwnyCuVSqXyI9jb+wdC1OYaTU65cgAAAABJRU5ErkJggg==",
    scroll_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAK8SURBVHhe7ZotcNtAEEYNAw0DCwMDCwsNCwMLCwsDwwIDCwsDCwsLAwsNAwMLw9y+tb5qrNV5Ust3WoF9Mzu2bqXd79b6WSW3SpIkSZLp7Ha7DXaP/fwzI+R7wh6wG0mZFzRcmYhOTizo2GLvJa095PxEwtcu/aK4lcR2kMR++SVOfg/a2l4SJFjEaX8M9L3wsZbcuhD44z6Lw84I7IGv5v/Q2si14fNOky3R5lLQJAfY5Pl4p11mhbxr8m/3Qg5g7Em71IXAv5TjkDu5Q0DTjXT06Ee50C716MIPIdlG7hCQsO6UjKh/ViqwJ+T0P0Q6PFkAueuhwJ4sgNxhSIcnCyB3PRTYM0jEtj2bH7HfnbsO9mjDvvP1Sql6uj1GxBQAkT803gTiPytVj1yesALM8aLkz7oSYQUodYvVUIEHXV7nGRFTALbtZaXq9f8Pmzw2et2V2xNTAIOxC6z4JnemFV9zGS8RV4C5kQ5PFkDueiiwJwsgdxjS4ckCyF0PBfYMErGdrbDGm0D8bIXBn3UlwgqQrTAisxXGSq3suZatcAnp8GQB5K6HAnuyAHKHIR2eLIDc9VBgzyAR25NaYT3iiq3uW3QRRsQUgEmc1Qpz/KjVfQsd6gkrQI1W+CTxOsYTVoCzWmEV8KT/7XdHjogpANuTW2GbPHbyIicd7okpgMHY1FZ40uImjisRV4C5kQ5PFkDueiiw51ruEMhvl1uJ+gXgBvWs4D2MfZE7BCTYvaNE/cWSTPZRwXsYs8de/SVp/8kRTVu560Lgz8oxgHFbuj7rcjnSXpPzW6dgiI1rt7oQ2/r8Y8tTFwH6rJFqd18iwWhl5pJA372ktoMkX5VvUaDLXsTmuR+R6JaETf76OwX75fmY92ZMwks7G7DRiu05IO8LZk+B0F5kDyJs0bLv7VvapVInSZJMZLX6C9ANo3n4DG9aAAAAAElFTkSuQmCC",
    chart_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAFqSURBVHhe7dkxTsNQEIRhlylzBEqOkYqKA3AMbkVJyTE4AiUlJZ3NJPxBMMmK4AhL72U+6RXRbuy3E1m2nCEiIiIiIiJiOdM0rcdxfNB61XrU52tKl0FDP2noL/r8QukyaOB3Zv/uinL/GNglAMr9Y2CXACj3j4FdAqDcPwZ2CYByST19PEHuxj30awAauo8nSPbvTgmgjydINu5OuQSOSQCU28HGXQKgXKLPJQDKy9PJZ92Xd9s+1F4AGnrWfZl212QAs+7L9Ln2AmADLgFQLtHnEgDlEn0uAVBeHhtwCYByiT6XACiX6HMJgPLy2IBLAJRL9LkEQLlEn0sAlJfHBlwCoFyizyUAyiX63P8FoIPv3/i8fZ6rDdv3FFrn/3Okg/x449Ma7f+8f462SXKsls2/RBTAMwdpEj/ginH+Tl/e6CBNXf972+G17hhlPh1rpbWplk5yo3WvdXusXq0FvrdmhIiIiAgzDB9NsoGkv6susQAAAABJRU5ErkJggg==",
    mail_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAANVSURBVHhe7ZotbBsxFMcLA8tWWFhYWFhYGFg4WA11rLCsMGRSyaTBSRsYW+Fg4WA0NFg4WGlSuv3+5xdpOdt3du6SOJp/0tOlfh/3/C7x1/WgUqlUKpVKpVKpVPp4eXm5QO6Qb38KhLwekRlyaSmPA7FPFNzdZj8g3zlyZl1YH2K9JtCzC7uX3FhX8sFZT36fO99AH9b7SeC4V1/7GPTjicuhdSsNHKaNd4DFYvGVi/TnpQid1AD9Hlnwd4i8nwKBZuYYBP09l4mZ7xzyuXaZhUH/aKZp4PDdfKMoKJdjc9kJ3P+QPD42CXWAjcay9Afm3Poh8C8u5+a2VbivBul5k0ga6Q/LHHK4NdetQMcv7anmMKwA3PCzfQyC/oFL3mibCfEn3EfjTxT0sZXq4G/AMcGvkGjl0f1Ehq/AAhD+iNidUzP6O7MNMbwApjtVR12TD7pn5KoJNBKE1VSn8SaI6aZmvtkCCD5r9P3imsOg/8Bl8FRJjNsmYATuoxnrxMwbnMZjvAIsoS07uVTwU5E1rkSJFdlpPcYvgKA96+uZAvaDfmZm1mYzBRDoUgaomZl3oo6pg+bmgU6FOTXzIM7SY3MFEOg1RfUtoTVFHZnLCrTLX1/pKOiTplpn7bHZAiwhyc5FCronZGWqpFmrur7ld/Jiy+zbbKcAAtveZSr6a7Od8rlvDMlabjtPj+0VQGDfu1FB/8M+BkGvcSX4k+nCeXtstwBL6MQ1krtuV+fX3nK7CB67KYCgM2eITmZ6UbGQQSe7FqrN7gog8NdU2Xmkjl7jxloLp39x0Tx2W4AldPLO4rX5hIyym3ThPMoogKAIb5HfCsp1gbwz1Sg02fqUUwBBPC183iCvrGk0XLoeZRVgk1i+bWoBTN2PObSpBTB18Vi+bWoBTN2PObTp3IOXAnlOXLoe6QVgavJOY2hrdm+lQ6p6XxgifZFFZ71dHG3arxfzPjBGJPe5qdPA4cp8V6Bd/4ZyYWZFQXo6RwyeKKndzNLAR3v5pN1b6dAPbcXzxy8cL12I/YZ+NG+L1gLnzvdwpUP+OkQdNm4R4IZA0TO7UtGT5zLOoE0gHWbcIznv47cO+enEWbPA5tYsBD9EvP/TKUCyD08rlUqlUqlUKv8nBwd/AYeOFBLrRpHhAAAAAElFTkSuQmCC",
    flame_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAOwSURBVHhe7ZovVONAEIcrkcjKSiQSiTyJPIlEIpHnTiKRSCQSiUQiTyKRJ3Hlvun+2muyu2loNt1NyPdeXl9nJ7Mzs5v9l8wmJiYmJiYOz+fn53y5XD5wfXA98v9EReOHYBcE/cbvBv7/5fohlfFCrCf14Leh7Eqq44P4Tq2lXahx0LnVLeOBuKzldwa/Bt173Tp8iMd75tswiiQQxzGB/HEhVUFuM8AV14tEHoNOAv4fxYJT8KtRn7+m9+RKgtysDA4NgrpTAB7r4Ncg2pWEC6kOA4K5kuMhLqVWAXk0Ccg/+BnGYskclcMeyK+lFgQVS8Kz066C/JWfI6mWC47GnvsHqTSCatPAWfYaAR9vnKtVFFDr1kPXps7YuuFcamWBY7bB8bq+ZF9+frnncmWgBvZepVIWOPYgHysgb3zum4jZhLJmBRw6dX5VIYBnqewFJmK9qqxegEO2pw9xKpW9wUZwXIEyxgIcWTh/qpCUO6l0AlM2Nb47q/9B1mpW6R0c+S2fNiCzbjuXSmew9WtleIvUdewFDhykdTA5d5Y9gqvKg4ED584Pj+TPJ0n1lsnI8u4W8SHUNd9UnBTsXquKDX3V1Roc8NbtfbUKds9URZ184wBOeXM09PJcYvfImffoPNXuBRUfu/o9enOIhHsDLuRZFVLxiavfo7cuSQJsS1wnz0xAxcEZQMW9QAJCZwXfKgGhc4JsCQg+AiruBRIQOl7PloDgHgCOpZIcEhDaGZ6p+LBQty2DQ9NgL7s07MYG3d4SvhMS4I3KyPY+AGkC094JEXW9qzgPOHAvXzYge1JxUsyuqtiA7FHFecAB7/wfmT0WSbul2ZPdOnnfGuFA7Mgq6WNg9mS6zkIq+cA57zgMmS1Zk7zEMDuyVwHZi1TygiM/5VMF5El6gdmRyQrIy/maBGdCs4G1WqexgPtjrZ+shyUBZy5WntXA0U4Ho9x/K1MVkPcy1XYCp0I7NWOvhRH2ggcgyMtq/TUNDtv6/UtbZPRt2gt+VoO83M/pcC7WZe2NcetWQz/2irzsT2bw0QatWMu1WrWhF0uidf287wHagJPnOBtate1sQVS8U+YtynwtHoJAo5/IxJJAUTR47ilv1N8FTge7slFPAqKm4PNueLqA89Evv1Rmo31ToobxXVAMc35HEqKfzyr4fIcdqSCIxiSEGE3wawimdRJGF/w2BBf9etRQksYZ/BqCjG1vk3xRMgiI94KAVy85+H23pKjoe0H8ed7sTkxMTMxms39Dfrr2RNAqGwAAAABJRU5ErkJggg==",
    info_v5 = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAS+SURBVHhe7ZstNDVBHMZFURRFURRFURRFURQ1URRFURRFURRF8Y2a+/6evc/FnY9rZ2b34pz9nTNn3fl45j/fH7s2JiYmJiYmJibGZjabbb+/v5/yvOB5j3vAPfN7xvPFvx8cfsZz10n/LhRiR4XBPamgpZDuGXfJn3uW/BvIYAy/70oxEK7EA2fxO8FAtfhtZ/FIoK9h8vt6BEZddBauCSrihsems/85MGILY+46q3qgFsRpXGuy06R4wPNYv+2nCfIff38L8TQsdmzK+lHmNiIL4W+4W5wK2bvFiHtEmmvcysog/BW372Trg7xV+O+MUzfddpIqSL+FU894k2YKh61vgiQzdftuDU9B2COPQddx9LSPyE6whKkx1jMcyCw75gkbdXJC+7zLKAF5q1G2HHUcyCA722PAmaONCllpfkgOP/zvHW140N+bZxNTU3iS7eIOcMXrOvkdKt8MR442LGSa7Pr4XztKb1RhTt7B7ysH9SbUWID/k6MMB7rJ1icz7cyKxjzx1fIRaB06Sm9Ic+3kS6hyHGUYEIz29vhp+Sme7UmnDVCKC0fpDWk20XudJ//EfsNMxgjlWqy42wqSatynOHGUIrAjORSgSi8CoWjmJ1O1fvUmh/RLPYrf2jtUtZjSkT7al+B35yhtZMRvHFwNGosLErVgU3e11hL4qZHahgECO51aAOLFE9aYYFLOzmNHqcOtswR+2oQ01SzptZ3WIUmHGS2vzVtndDSMlsCvradKwFofyGAHV4NGOAe8OKgaZKJtMrpte4LQUIHfpYOrQSN1ums6zKCpI/cS+L06uA4EovM+fs2bDEuFNFUA6ZPLq4PrUA1a5wPVtIOrsVRIawUkJ0Ko17VASPPlg3VCWitgcy4TUa9La0fHTvyal0BLhfy+HkBhUzc/zVtM64Q0VQC27lsnpH7JRlSnvZDiQ0uIdUJae8DRXOYT9WAH14FAah9QfP4PsVRIaw9IbYefHVwHAlfW+gC/ITYtKVorILqwkZ+D60AjubYi3HQXb5mQ6gogrU6E0eYKv1NHqQeRaC8ATfOANUKqKwAbo12gaepVHYin5oGmG5e5SkRLBaS6/6OD20AoeQOLf/WW2BIhVRWAHbnl79xR2kBo8Hu3uUJEbQWkzitNN1YRiJ10ygFkVHUydPKQ4gogTc6uqvvKlaRqWuBffDhy0pCiCiDffVxq5h+29RcgGu20hDKUMY7WC+IvVaaN7j2ciKuXpS9d4phhxn4KMo2unQT+mg96v+Iirj6M6A5aKjyudy8iiQqf642qlKbrupUgnq15FYRH7/dyxNXxVRut3m90iasPsFblP/73Q8rEmeVoPiylIM/jb/Id56VoCmU2zzMNhqqLDmIQWprsUqfSr4w37nP0aBFVhD6KKvo+aAFp9B1A9mOML6y/8AswUK2TOitEuDBatzXul67V+K23z90XYzi9L0h+APEV4hRNnqOBLdlZeSzIr2jVWQsYpe+Ce/WGWtDXkNPL2nG/BaoFw7S06YXnt124FDR1OTP8Dm8MMFTv/tQjkhunvpBel7Jq8eqj8o+D8ZojTnH6DDa3fe0gXC9LtXLopezf/5+BVVDAbjWwG2/7OjExMTExkWBj4z8KzzGQime7vAAAAABJRU5ErkJggg==",
}

local assetCache = {}

local function decodeBase64(data)
    local native, raw
    pcall(function() native = (crypt and (crypt.base64decode or (crypt.base64 and crypt.base64.decode))) or base64_decode end)
    if native then pcall(function() raw = native(data) end) end
    if type(raw) == "string" and raw:sub(2, 4) == "PNG" then return raw end

    local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local map, out, acc, bits = {}, {}, 0, 0
    for i = 1, 64 do map[chars:sub(i, i)] = i - 1 end
    for ch in data:gmatch("[%w%+/]") do
        acc = acc * 64 + map[ch]
        bits += 6
        if bits >= 8 then
            bits -= 8
            out[#out + 1] = string.char(math.floor(acc / 2 ^ bits) % 256)
            acc = acc % 2 ^ bits
        end
    end
    return table.concat(out)
end

local function loadAsset(name)
    if assetCache[name] ~= nil then return assetCache[name] or nil end
    local resolved
    pcall(function()
        local custom = getcustomasset or getsynasset
        local data = assets[name]
        if not (custom and writefile and isfile and data) then return end
        if makefolder and isfolder and not isfolder("NSMW_UI") then makefolder("NSMW_UI") end
        local path = "NSMW_UI/asset_" .. name .. ".png"
        if not isfile(path) then writefile(path, decodeBase64(data)) end
        resolved = custom(path)
    end)
    assetCache[name] = (type(resolved) == "string" and resolved ~= "") and resolved or false
    return assetCache[name] or nil
end

local function new(className, props, children)
    local inst = Instance.new(className)
    if inst:IsA("GuiObject") then inst.BorderSizePixel = 0 end
    for k, v in pairs(props or {}) do if k ~= "Parent" then inst[k] = v end end
    for _, child in ipairs(children or {}) do child.Parent = inst end
    if props and props.Parent then inst.Parent = props.Parent end
    return inst
end

local function corner(r)
    return new("UICorner", { CornerRadius = r == "full" and UDim.new(1, 0) or UDim.new(0, r) })
end

local function stroke(parent, color, thickness, transparency)
    return new("UIStroke", { Parent = parent, Color = color, Thickness = thickness or 1, Transparency = transparency or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

local function applyFont(obj, weight)
    if hasBuilderSans then pcall(function() obj.FontFace = Font.new(builderSans, weight or Enum.FontWeight.Medium) end) end
end

local function txt(parent, props)
    local weight = props.Weight
    props.Weight = nil
    props.Parent = parent
    props.BackgroundTransparency = 1
    props.Font = props.Font or fn
    props.TextColor3 = props.TextColor3 or white
    props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
    local label = new("TextLabel", props)
    applyFont(label, weight or (props.Font == fnk and Enum.FontWeight.ExtraBold) or (props.Font == fnb and Enum.FontWeight.SemiBold) or Enum.FontWeight.Medium)
    return label
end

local function safeCall(fnRef, ...)
    if type(fnRef) ~= "function" then return end
    local ok, err = pcall(fnRef, ...)
    if not ok then warn("[nsmw/ui] " .. tostring(err)) end
    return ok
end

local function isPress(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
local function isMove(i) return i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch end
local function sameDrag(startIn, i)
    if not startIn then return false end
    if startIn.UserInputType == Enum.UserInputType.Touch then return i == startIn end
    return isMove(i) or i.UserInputType == Enum.UserInputType.MouseButton1
end

local function guiParent()
    local ok, hui = pcall(function() return gethui and gethui() end)
    if ok and hui then return hui end
    local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok2 and cg then
        local probe = Instance.new("Folder")
        local okParent = pcall(function() probe.Parent = cg end)
        probe:Destroy()
        if okParent then return cg end
    end
    return lp:WaitForChild("PlayerGui")
end

local function keyFromName(name)
    if typeof(name) == "EnumItem" and name.EnumType == Enum.KeyCode then name = name.Name end
    if type(name) ~= "string" then return nil end
    local ok, code = pcall(function() return Enum.KeyCode[name] end)
    return ok and typeof(code) == "EnumItem" and code ~= Enum.KeyCode.Unknown and code or nil
end

local function contrastText(accent)
    return (0.299 * accent.R + 0.587 * accent.G + 0.114 * accent.B) > 0.62 and rgb(14, 14, 14) or white
end

local function parseArgs(flag, opts)
    if type(flag) == "table" then return flag.flag, flag end
    return flag, opts or {}
end

local function pressFx(btn, tween)
    local sc = btn:FindFirstChildOfClass("UIScale") or new("UIScale", { Parent = btn })
    btn.MouseButton1Down:Connect(function() tween(sc, 0.08, { Scale = 0.97 }) end)
    btn.MouseButton1Up:Connect(function() tween(sc, 0.16, { Scale = 1 }) end)
    btn.MouseLeave:Connect(function() tween(sc, 0.2, { Scale = 1 }) end)
end

local function makeIcon(hold, iconId, fallbackName, size)
    local file = tostring(iconId or ""):match("^file:([%w_]+)")
    local asset = file and loadAsset(file .. "_v5") or nil
    if asset then
        return new("ImageLabel", { Parent = hold, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = asset, ImageColor3 = rgb(90, 90, 90), ScaleType = Enum.ScaleType.Fit, ZIndex = 6 }), "ImageColor3"
    end
    return txt(hold, { Size = UDim2.fromScale(1, 1), Text = string.upper(tostring(fallbackName):sub(1, 1)), Font = fnk, TextSize = size or 14, TextColor3 = rgb(90, 90, 90), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 }), "TextColor3"
end

local function makePillButton(ctx, parent, text)
    local tween = ctx.tween
    local b = new("TextButton", { Parent = parent, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(64, ctx.touch and 40 or 28), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = ctx.acc, BackgroundTransparency = 0.93, AutoButtonColor = false, Text = tostring(text), Font = fnb, TextSize = 13, TextColor3 = ctx.acc, ZIndex = 6 }, { corner(5) })
    new("UIPadding", { Parent = b, PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) })
    applyFont(b, Enum.FontWeight.Bold)
    ctx.onAcc(stroke(b, ctx.acc, 1, 0.72), "Color")
    ctx.onAcc(b, "TextColor3", function() return b.BackgroundTransparency > 0.5 end)
    ctx.onAcc(b, "BackgroundColor3")
    b.MouseEnter:Connect(function() tween(b, 0.15, { BackgroundTransparency = 0, TextColor3 = contrastText(ctx.acc) }) end)
    b.MouseLeave:Connect(function() tween(b, 0.16, { BackgroundTransparency = 0.93, TextColor3 = ctx.acc }) end)
    pressFx(b, tween)
    return b
end

local function makeKeyButton(ctx, parent, xRight)
    local kb = new("TextButton", { Parent = parent, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, xRight or 0, 0.5, 0), Size = UDim2.new(0,76,1,-6), AutoButtonColor = false, Text = "None", Font = fn, TextSize = 12, TextColor3 = colors.off, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6 }, { corner(5) })
    ctx.onField(kb, stroke(kb, colors.fieldLine))
    applyFont(kb)
    kb.MouseEnter:Connect(function() ctx.tween(kb, 0.15, { TextColor3 = ctx.acc }) end)
    return kb
end

local function attachToggle(ctx, g, flag, opts)
    local tween = ctx.tween
    flag, opts = parseArgs(flag, opts)
    local state = toggleState(opts, ctx.rt._flags[flag])
    local title = tostring(opts.title or flag or "Toggle")
    local wantKey = opts.keybind == true and not ctx.touchOnly
    local merged = not g.headUsed and g.rows == 0 and string.lower(title) == string.lower(g.title)
    local m = { _group = g, kind = "toggle", title = title, default = opts.default == true }
    local render, r, tl, cbParts, kb
    function m:set_value(val, silent)
        state = val == true
        if flag then ctx.rt._flags[flag] = state; ctx.changed() end
        render(true)
        if not silent then safeCall(opts.callback, state) end
    end

    if merged then
        g.headUsed = true
        if wantKey then
            local kr = g._row()
            g._label(kr, title .. " Hotkey", 80, true)
            kb = makeKeyButton(ctx, kr)
            g._register(kr, title .. " hotkey")
        end
        r = new("Frame", { Parent = g.box, LayoutOrder = g._nextOrder(), Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, ZIndex = 3 })
        local track = new("Frame", { Parent = g._head, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(36, 18), BackgroundColor3 = colors.swOff, ZIndex = 6 }, { corner("full") })
        local knob = new("Frame", { Parent = track, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = white, ZIndex = 7 }, { corner("full") })
        g._title.Size = UDim2.new(1, -120, 1, 0)
        g._fold.Size = UDim2.new(1, -54, 1, 0)
        ctx.onAcc(track, "BackgroundColor3", function() return state end)
        ctx.onAcc(knob, "BackgroundColor3", function() return state end, contrastText)
        new("TextButton", { Parent = g._head, AnchorPoint = Vector2.new(1,0), Position = UDim2.fromScale(1,0), Size = UDim2.new(0,54,1,0), BackgroundTransparency = 1, Text = "", ZIndex = 8 }).Activated:Connect(function() m:set_value(not state) end)
        render = function(anim)
            local bg = state and ctx.acc or colors.swOff
            local pos = state and UDim2.new(1, -15, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
            knob.BackgroundColor3 = state and contrastText(ctx.acc) or white
            if anim then tween(track, 0.16, { BackgroundColor3 = bg }); tween(knob, 0.16, { Position = pos })
            else track.BackgroundColor3 = bg; knob.Position = pos end
        end
        g._register(r, title, opts.description, g._head)
    else
        r = g._row(math.max(ctx.rowH, #title > 60 and 54 or #title > 34 and 38 or 0))
        tl = g._label(r, title, wantKey and 108 or 26, state)
        local cb = new("Frame", { Parent = r, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = ctx.acc, BackgroundTransparency = 1, ZIndex = 5 }, { corner(2) })
        local st = stroke(cb, colors.checkLine, 1)
        local mark = new("Frame", { Parent = cb, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 6, Visible = false })
        local tc = contrastText(ctx.acc)
        ctx.marks[#ctx.marks + 1] = new("Frame", { Parent = mark, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(4, 7), Size = UDim2.fromOffset(5, 1.8), Rotation = 45, BackgroundColor3 = tc, BorderSizePixel = 0, ZIndex = 7 })
        ctx.marks[#ctx.marks + 1] = new("Frame", { Parent = mark, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(7.5, 5.5), Size = UDim2.fromOffset(7, 1.8), Rotation = -50, BackgroundColor3 = tc, BorderSizePixel = 0, ZIndex = 7 })
        cbParts = { cb = cb, st = st, mark = mark, sc = new("UIScale", { Parent = cb }) }

        if wantKey then kb = makeKeyButton(ctx, r, -24) end
        new("TextButton", { Parent = r, Size = UDim2.new(1, wantKey and -100 or 0, 1, 0), BackgroundTransparency = 1, Text = "", ZIndex = 7 }).Activated:Connect(function() m:set_value(not state) end)
        if wantKey then
            new("TextButton", { Parent = r, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 2, 0, 0), Size = UDim2.new(0, 18, 1, 0), BackgroundTransparency = 1, Text = "", ZIndex = 8 }).Activated:Connect(function() m:set_value(not state) end)
        end
        ctx.onAcc(cb, "BackgroundColor3")
        ctx.onAcc(st, "Color", function() return state end)
        render = function(anim)
            cbParts.cb.BackgroundTransparency = state and 0 or 1
            cbParts.st.Color = state and ctx.acc or colors.checkLine
            cbParts.mark.Visible = state
            if anim then
                cbParts.sc.Scale = 0.7
                tween(cbParts.sc, 0.15, { Scale = 1.2 })
                tween(tl, 0.18, { TextColor3 = state and colors.on or colors.off })
            else
                cbParts.sc.Scale = 1.2
                tl.TextColor3 = state and colors.on or colors.off
            end
        end
    end

    m.frame = r
    render(false)
    function m:get_value() return state end
    function m:set_visible(x) if merged then g.card.Visible = x else r.Visible = x end end
    function m:is_visible() if merged then return g.card.Visible end; return r.Visible end

    if flag then ctx.rt._flags[flag] = state; ctx.rt._byFlag[flag] = m end
    ctx.rt._allToggles[#ctx.rt._allToggles + 1] = m
    if not merged then g._register(r, title, opts.description) end
    if not ctx.touchOnly and opts.keybind ~= false then
        local entry = g.entries[#g.entries]
        local legacy = entry.key:gsub("^NSMW_UI_Fav:","NSMW_UI_Key:")
        local key = flag and flag .. "__key" or opts.bind_id and "NSMW_UI_Key:" .. opts.bind_id or legacy
        if not flag and key ~= legacy and ctx.rt._flags[legacy] then
            ctx.rt._flags[key] = ctx.rt._flags[key] or ctx.rt._flags[legacy]
            ctx.rt._flags[legacy] = nil
            ctx.changed()
        end
        entry.bind = ctx.bind(g, r, kb, key, opts.key_action or function() m:set_value(not state) end)
    end
    if opts.callback and (state or (flag and m.default)) then
        task.defer(function()
            if not ctx.rt._unloaded and not g.removed then safeCall(opts.callback, state) end
        end)
    end
    return m
end

local function attachSlider(ctx, g, flag, opts)
    local tween = ctx.tween
    flag, opts = parseArgs(flag, opts)
    local mn, mx = tonumber(opts.minimum or opts.min) or 0, tonumber(opts.maximum or opts.max) or 100
    local def = math.clamp(tonumber(opts.default) or mn, mn, mx)
    local value = math.clamp((flag and tonumber(ctx.rt._flags[flag])) or def, mn, mx)
    local title = tostring(opts.title or flag or "Slider")
    local barH = ctx.touch and 40 or 22
    local r = g._row(ctx.rowH + barH)
    local tl = g._label(r, title, 84, true)
    tl.Size = UDim2.new(1, -84, 1, -barH)

    local valBox = new("Frame", { Parent = r, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0,80,1,-barH), BackgroundTransparency = 1, ZIndex = 4 }, { corner(5) })
    local valSt = stroke(valBox, colors.fieldLine, 1, 1)
    ctx.onField(valBox, valSt)
    local valTxt = new("TextBox", { Parent = valBox, Position = UDim2.fromOffset(3, 0), Size = UDim2.new(1, -6, 1, 0), BackgroundTransparency = 1, Text = "", ClearTextOnFocus = false, Font = fnb, TextSize = 13, TextColor3 = ctx.acc:Lerp(white, 0.24), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })
    applyFont(valTxt, Enum.FontWeight.Bold)
    ctx.valTexts[#ctx.valTexts + 1] = valTxt

    local track = new("Frame", { Parent = r, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0,7,1,-barH / 2 - 2), Size = UDim2.new(1, -14, 0, 4), BackgroundColor3 = colors.swOff, ZIndex = 4 }, { corner("full") })
    local fill = new("Frame", { Parent = track, Size = UDim2.fromScale(0, 1), BackgroundColor3 = ctx.acc, BorderSizePixel = 0, ZIndex = 5 }, { corner("full") })
    ctx.onAcc(fill, "BackgroundColor3")
    local thumb = new("Frame", { Parent = fill, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = white, ZIndex = 6 }, { corner("full") })
    local hitBar = new("TextButton", { Parent = r, Position = UDim2.new(0,0,1,-barH), Size = UDim2.new(1, 0, 0, barH), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 7 })
    local hovering = false
    if not ctx.touchOnly then
        hitBar.MouseEnter:Connect(function()
            hovering = true
            if not ctx.drag then tween(thumb,0.12,{ Size = UDim2.fromOffset(14,14) }) end
        end)
        hitBar.MouseLeave:Connect(function()
            hovering = false
            if not ctx.drag then tween(thumb,0.12,{ Size = UDim2.fromOffset(12,12) }) end
        end)
    end

    local function snap(x)
        return snapSlider(x,mn,mx,opts.increment,opts.rounding)
    end

    local function render(val, anim)
        local alpha = mx > mn and (val - mn) / (mx - mn) or 0
        if anim then tween(fill, 0.12, { Size = UDim2.fromScale(alpha, 1) }, Enum.EasingStyle.Quad) else fill.Size = UDim2.fromScale(alpha, 1) end
        valTxt.Text = tostring(val) .. (opts.suffix or "")
    end
    render(value, false)

    local m = { frame = r, kind = "slider", title = title, min = mn, max = mx, default = def }
    local function commit(val, silent, anim)
        val = snap(val)
        local changed = val ~= value
        value = val
        render(val, anim)
        if flag then ctx.rt._flags[flag] = val; if changed then ctx.changed() end end
        if not silent and changed then safeCall(opts.callback, val) end
    end
    function m:set_value(val, silent)
        local nv = snap(tonumber(val) or mn)
        value = nv
        render(nv, true)
        if flag then ctx.rt._flags[flag] = nv; ctx.changed() end
        if not silent then safeCall(opts.callback, nv) end
    end
    function m:get_value() return value end
    function m:set_visible(x) r.Visible = x end
    function m:is_visible() return r.Visible end

    if flag then ctx.rt._flags[flag] = value; ctx.rt._byFlag[flag] = m end
    if value ~= def then task.defer(safeCall, opts.callback, value) end

    local function setFromX(x)
        commit(mn + (mx - mn) * math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1), false, false)
    end
    hitBar.InputBegan:Connect(function(i)
        if not isPress(i) or ctx.drag then return end
        local scroll = g.page.scroll
        scroll.ScrollingEnabled = false
        ctx.drag = { input = i, move = setFromX, finish = function()
            scroll.ScrollingEnabled = true
            local size = hovering and 14 or 12
            tween(thumb, 0.14, { Size = UDim2.fromOffset(size, size) })
            tween(valTxt, 0.15, { TextColor3 = ctx.acc:Lerp(white, 0.24) })
            tween(tl, 0.15, { TextColor3 = colors.on })
        end }
        tween(thumb, 0.12, { Size = UDim2.fromOffset(16, 16) })
        tween(valTxt, 0.15, { TextColor3 = ctx.acc })
        tween(tl, 0.15, { TextColor3 = white })
        setFromX(i.Position.X)
    end)

    valBox.MouseEnter:Connect(function() if not valTxt:IsFocused() then tween(valBox, 0.15, { BackgroundTransparency = 0.4 }) end end)
    valBox.MouseLeave:Connect(function() if not valTxt:IsFocused() then tween(valBox, 0.2, { BackgroundTransparency = 1 }) end end)
    valTxt.Focused:Connect(function()
        valTxt.Text, valTxt.TextColor3 = tostring(value), white
        tween(valBox, 0.15, { BackgroundTransparency = 0 })
        tween(valSt, 0.15, { Color = ctx.acc, Transparency = 0 })
        pcall(function() valTxt.CursorPosition, valTxt.SelectionStart = #valTxt.Text + 1, 1 end)
    end)
    valTxt.FocusLost:Connect(function()
        local n = tonumber((valTxt.Text:gsub(",", "."):gsub("[^%d%.%-]", "")))
        tween(valBox, 0.2, { BackgroundTransparency = 1 })
        tween(valSt, 0.2, { Color = ctx.theme.line, Transparency = 1 })
        valTxt.TextColor3 = ctx.acc:Lerp(white, 0.24)
        if n then commit(n, false, true) end
        render(value, false)
    end)

    g._register(r, title, opts.description)
    return m
end

local function attachDropdown(ctx, g, flag, opts)
    local tween = ctx.tween
    flag, opts = parseArgs(flag, opts)
    local options = opts.options or {}
    local def = opts.default ~= nil and opts.default or options[1]
    local cur = (flag and ctx.rt._flags[flag] ~= nil and table.find(options, ctx.rt._flags[flag])) and ctx.rt._flags[flag] or def
    local title = tostring(opts.title or flag or "Dropdown")
    local r = g._row(math.max(ctx.rowH, #title > 17 and 38 or 0))
    local label = g._label(r, title, 0, true)
    label.Size = UDim2.new(0.5, -6, 1, 0)

    local field = new("TextButton", { Parent = r, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -1, 0, 2), Size = UDim2.new(0.5, -1, 1, -4), AutoButtonColor = false, Text = "", ZIndex = 5 }, { corner(5) })
    local fst = stroke(field, colors.fieldLine, 1)
    ctx.onField(field, fst)
    local curTxt = txt(field, { Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -28, 1, 0), Text = "", TextSize = 13, TextColor3 = colors.on, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6 })
    local arrow = new("Frame", { Parent = field, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -5, 0.5, 0), Size = UDim2.fromOffset(8, 8), BackgroundTransparency = 1, ZIndex = 6 })
    for k = -1, 1, 2 do
        new("Frame", { Parent = arrow, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, k * 1.6, 0.5, 0), Size = UDim2.fromOffset(5, 1.4), Rotation = k * -45, BackgroundColor3 = colors.dim, BorderSizePixel = 0, ZIndex = 7 })
    end

    local rowH = ctx.touch and 44 or 32
    local popup = new("Frame", { Parent = r, Visible = false, Active = true, ZIndex = 26 }, { corner(8) })
    ctx.onField(popup, stroke(popup, colors.fieldLine))
    local list = new("ScrollingFrame", { Parent = popup, BackgroundTransparency = 1, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = colors.dim, ZIndex = 8, ClipsDescendants = true })
    new("UIListLayout", { Parent = list, SortOrder = Enum.SortOrder.LayoutOrder })
    local filter = new("TextBox", { Parent = popup, Position = UDim2.fromOffset(12,4), Size = UDim2.new(1,-24,0,rowH), BackgroundTransparency = 1, Text = "", PlaceholderText = "Filter options...", PlaceholderColor3 = colors.faint, TextColor3 = colors.on, TextSize = 13, Font = fn, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, Visible = false, ZIndex = 8 })
    local caption = txt(popup, { Position = UDim2.fromOffset(12,4), Size = UDim2.new(1,-56,0,rowH), Text = title, Font = fnb, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, Visible = false, ZIndex = 8 })
    local dismiss = new("TextButton", { Parent = popup, Position = UDim2.new(1,-44,0,4), Size = UDim2.fromOffset(44,rowH), BackgroundTransparency = 1, Text = "×", TextSize = 20, TextColor3 = colors.dim, Visible = false, ZIndex = 9 })
    dismiss.Activated:Connect(ctx.closeDrops)
    local empty = txt(list, { Size = UDim2.new(1,0,0,rowH), Text = "No options", TextSize = 13, TextColor3 = colors.dim, TextXAlignment = Enum.TextXAlignment.Center, Visible = false, ZIndex = 9 })

    local m = { frame = r, kind = "dropdown", title = title }
    local isOpen, items, dirty = false, {}, true

    local function paint()
        curTxt.Text = tostring(cur == nil and "-" or cur)
        for o, b in pairs(items) do
            b.TextColor3 = o == cur and ctx.acc or colors.dim
            b.Check.Visible = o == cur
        end
    end

    local function filterItems()
        local q, any = string.lower(filter.Text), false
        for o, b in pairs(items) do
            b.Visible = string.find(string.lower(tostring(o)), q, 1, true) ~= nil
            any = any or b.Visible
        end
        empty.Visible = not any
        list.CanvasPosition = Vector2.zero
    end
    filter:GetPropertyChangedSignal("Text"):Connect(filterItems)

    function m:set_value(val, silent)
        cur = val
        paint()
        if flag then ctx.rt._flags[flag] = val; ctx.changed() end
        if not silent then safeCall(opts.callback, val) end
    end
    local function build()
        dirty = false
        for _, b in pairs(items) do b:Destroy() end
        items = {}
        for i, o in ipairs(options) do
            if items[o] then continue end
            local b = new("TextButton", { Parent = list, LayoutOrder = i, Size = UDim2.new(1, -24, 0, rowH), BackgroundColor3 = white, BackgroundTransparency = 1, AutoButtonColor = false, Text = "  " .. tostring(o), Font = fn, TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = colors.dim, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 9 })
            txt(b, { Name = "Check", Position = UDim2.fromScale(1,0), Size = UDim2.new(0,20,1,0), Text = "✓", TextSize = 14, TextColor3 = colors.on, ZIndex = 10 })
            applyFont(b)
            if opts.swatch then
                local okS, cS = pcall(opts.swatch, o)
                if okS and typeof(cS) == "Color3" then
                    b.Text = "      " .. tostring(o)
                    new("Frame", { Parent = b, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 5, 0.5, 0), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = cS, ZIndex = 10 }, { corner("full") })
                end
            end
            b.MouseEnter:Connect(function() tween(b, 0.1, { BackgroundTransparency = 0.94 }) end)
            b.MouseLeave:Connect(function() tween(b, 0.12, { BackgroundTransparency = 1 }) end)
            b.Activated:Connect(function() ctx.closeDrops(); m:set_value(o) end)
            items[o] = b
        end
        paint()
        filterItems()
    end

    local function place(animate)
        local host = ctx.backdrop.Parent
        local scale = host.AbsoluteSize.X / ctx.root.Size.X.Offset
        if scale <= 0 then return end
        local sheet = ctx.touch or ctx.root.Size.X.Offset < 520
        local delta = (field.AbsolutePosition - host.AbsolutePosition) / scale
        local size = field.AbsoluteSize / scale
        filter.Visible = #options > 8
        caption.Visible, dismiss.Visible = sheet and not filter.Visible, sheet
        filter.Size = UDim2.new(1,sheet and -60 or -24,0,rowH)
        local top = (sheet or filter.Visible) and rowH + 4 or 4
        local wanted = top + 4 + math.clamp(#options,1,6) * rowH
        local x, y, w, h = popupBounds(ctx.root.Size.X.Offset, ctx.availableHeight(), delta.X, delta.Y, size.X, size.Y, wanted, sheet)
        popup.Size = UDim2.fromOffset(w,h)
        ctx.backdrop.BackgroundTransparency = sheet and 0.48 or 1
        if animate then popup.Position = UDim2.fromOffset(x,y + (sheet and 16 or 4)) end
        tween(popup, animate and 0.15 or 0, { Position = UDim2.fromOffset(x,y) })
        list.Position, list.Size = UDim2.fromOffset(4,top), UDim2.new(1,-8,1,-top-4)
    end
    local function setOpenD(on)
        isOpen = on
        tween(arrow, 0.16, { Rotation = on and 180 or 0 })
        tween(fst, 0.16, { Color = on and ctx.acc or ctx.theme.line })
        ctx.backdrop.Visible = on
        ctx.placeDrop = on and place or nil
        if not on then
            popup.Visible = false
            if filter:IsFocused() then filter:ReleaseFocus() end
            popup.Parent = r
            return
        end
        popup.Parent, popup.Visible = ctx.backdrop.Parent, true
        place(true)
        filter.Text = ""
        if dirty then build() else paint(); filterItems() end
    end

    field.Activated:Connect(function()
        local opening = not isOpen
        ctx.closeDrops()
        if opening then ctx.openDrop = setOpenD; setOpenD(true) end
    end)
    paint()

    function m:get_value() return cur end
    function m:set_options(newOpts, sel)
        options = newOpts or {}
        if sel ~= nil then cur = sel elseif not table.find(options, cur) then cur = options[1] end
        if isOpen then ctx.closeDrops() end
        dirty = true
        paint()
    end
    function m:add_option(o, sel)
        table.insert(options, o)
        dirty = true
        if isOpen then setOpenD(true) end
        if sel then self:set_value(o) end
    end
    function m:get_options() return options end
    function m:set_visible(x) if isOpen and not x then ctx.closeDrops() end; r.Visible = x end
    function m:is_visible() return r.Visible end

    if flag then ctx.rt._flags[flag] = cur; ctx.rt._byFlag[flag] = m end
    if cur ~= def then task.defer(safeCall, opts.callback, cur) end
    g._register(r, title, opts.description)
    return m
end

local function attachButton(ctx, g, flag, opts)
    flag, opts = parseArgs(flag, opts)
    local title = tostring(opts.title or "Button")
    local r = g._row(math.max(ctx.rowH + 2, #title > 28 and 40 or 0))
    local label = g._label(r, title, 74, true)
    local b = makePillButton(ctx, r, opts.button_text or "Run")
    b.Size = UDim2.new(0,64,1,-6)
    local original, busy = b.Text, false
    local function fitLabel()
        if r.AbsoluteSize.X > 0 then label.Size = UDim2.new(math.max(0, 1 - b.AbsoluteSize.X / r.AbsoluteSize.X), -8, 1, 0) end
    end
    b:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitLabel)
    r:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitLabel)
    fitLabel()
    b.Activated:Connect(function()
        if busy then return end
        busy = true
        local ok = safeCall(opts.callback)
        busy = false
        if not b.Parent then return end
        b.Text = ok and "Done" or "Failed"
        task.delay(0.8, function() if b.Parent then b.Text = original end end)
    end)
    g._register(r, title, opts.description)
    return { frame = r, kind = "button", title = title, set_visible = function(_, x) r.Visible = x end, is_visible = function() return r.Visible end }
end

local function attachTextbox(ctx, g, flag, opts)
    local tween = ctx.tween
    flag, opts = parseArgs(flag, opts)
    local title = tostring(opts.title or flag or "Text")
    local r = g._row(math.max(ctx.rowH, #title > 17 and 38 or 0))
    g._label(r, title, 0, true).Size = UDim2.new(0.5, -6, 1, 0)
    local field = new("Frame", { Parent = r, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0.5, 0, 1, -4), BackgroundColor3 = colors.field, ClipsDescendants = true, ZIndex = 5 }, { corner(6) })
    local fst = stroke(field, colors.fieldLine, 1)
    ctx.onField(field, fst)
    local tb = new("TextBox", { Parent = field, Position = UDim2.fromOffset(7, 0), Size = UDim2.new(1, -14, 1, 0), BackgroundTransparency = 1, Text = (flag and type(ctx.rt._flags[flag]) == "string") and ctx.rt._flags[flag] or tostring(opts.default or ""), PlaceholderText = tostring(opts.placeholder or ""), PlaceholderColor3 = colors.faint, TextColor3 = colors.on, Font = fn, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, ZIndex = 6 })
    applyFont(tb)
    tb.Focused:Connect(function() tween(fst, 0.2, { Color = ctx.acc }) end)
    tb.FocusLost:Connect(function(enter)
        tween(fst, 0.16, { Color = ctx.theme.line })
        if flag then ctx.rt._flags[flag] = tb.Text; ctx.changed() end
        safeCall(opts.callback, tb.Text, enter)
    end)
    local m = { frame = r, kind = "textbox", title = title }
    function m:get_value() return tb.Text end
    function m:set_value(x) tb.Text = tostring(x or "") end
    function m:clear() tb.Text = "" end
    function m:focus() tb:CaptureFocus() end
    function m:set_visible(x) r.Visible = x end
    function m:is_visible() return r.Visible end
    g._register(r, title, opts.description)
    return m
end

local function attachLabel(_, g, flag, opts)
    local rawText = type(flag) == "string" and opts == nil and flag or nil
    flag, opts = parseArgs(flag, opts)
    local hasTitle = opts.title ~= nil
    local title = hasTitle and tostring(opts.title) or ""
    local bodyText = tostring(opts.text ~= nil and opts.text or rawText or (not hasTitle and flag) or "")
    local r = g._row(0)
    r.Size = UDim2.new(1, 0, 0, 0)
    r.AutomaticSize = Enum.AutomaticSize.Y
    new("UIPadding", { Parent = r, PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 4) })
    local tl = hasTitle and txt(r, { Size = UDim2.new(1, 0, 0, 16), Text = title, Font = fnb, TextSize = 12, TextColor3 = colors.on, ZIndex = 4 }) or nil
    local bodyTxt = txt(r, { Position = UDim2.fromOffset(0, hasTitle and 18 or 0), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = bodyText, Font = fn, TextSize = 13, TextColor3 = colors.dim, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 4 })
    local m = { frame = r, kind = "label", title = title }
    function m:set_text(t) bodyTxt.Text = tostring(t or "") end
    function m:get_text() return bodyTxt.Text end
    function m:set_title(t) if tl then tl.Text = tostring(t or "") end end
    function m:set_visible(x) r.Visible = x end
    function m:is_visible() return r.Visible end
    g._register(r, hasTitle and title or bodyText, opts.description)
    if not hasTitle then g.entries[#g.entries].title = g.title end
    return m
end

local function setupBindings(ctx, panelDefault)
    local binds, flags = ctx.binds, ctx.rt._flags
    function ctx.cancelCapture()
        local b = ctx.capturing
        if not b then return end
        ctx.capturing = nil
        b.paint()
        ctx.refreshPalette(true)
    end
    function ctx.capture(b)
        local old = ctx.capturing
        ctx.cancelCapture()
        if old == b then return end
        ctx.capturing = b
        b.paint()
        ctx.refreshPalette(true)
    end
    function ctx.bind(g, row, kb, flag, action, opts)
        local panel = opts and opts.on_change and not action and opts.default == ctx.rt:get_toggle_key()
        local default = opts and keyFromName(opts.default)
        local b = { group = g, row = row, fn = action, key = nil }
        function b.paint(button)
            local target = button or kb
            if not target or not target.Parent then return end
            target.Text = ctx.capturing == b and "Press key" or b.key and b.key.Name or (button and "Bind" or "None")
            target.TextColor3 = ctx.capturing == b and ctx.acc or b.key and colors.on or colors.off
        end
        function b.set(code, silent)
            if action then
                if not assignShortcut(binds,b,code,keyFromName(ctx.rt:get_toggle_key())) then return false end
            else
                if code and binds[code] then return false end
                b.key = code
            end
            b.paint()
            if not silent then
                if flag then flags[flag] = code and code.Name or nil; ctx.changed() end
                if opts and opts.on_change and code then safeCall(opts.on_change,code.Name) end
            end
            return true
        end
        function b.accept(code)
            if code == Enum.KeyCode.Unknown then return end
            if code == Enum.KeyCode.Backspace then
                code = panel and panelDefault or default
            end
            if code ~= Enum.KeyCode.Escape and not b.set(code) then
                ctx.rt:notify({title = "Key already in use", text = code.Name .. " is assigned to another control."})
            end
            ctx.cancelCapture()
        end
        local saved = flag and flags[flag]
        if not b.set(keyFromName(saved) or default,true) then b.paint() end
        if kb then
            kb.MouseLeave:Connect(function() b.paint() end)
            kb.Activated:Connect(function() ctx.capture(b) end)
        end
        return b
    end
end

local function attachKeybind(ctx, g, flag, opts)
    flag, opts = parseArgs(flag, opts)
    local title = tostring(opts.title or "Keybind")
    local r = g._row()
    g._label(r, title, 92, true)
    local kb = makeKeyButton(ctx, r)
    local bind = ctx.bind(g,r,kb,flag,opts.callback,opts)
    if ctx.touchOnly then r.Visible = false end
    g._register(r, title, opts.description)
    return { frame = r, kind = "keybind", title = title, get_value = function() return bind.key and bind.key.Name or nil end, set_value = function(_, k) bind.set(keyFromName(k),true) end, set_visible = function(_, x) r.Visible = x end, is_visible = function() return r.Visible end }
end

local function makePalette(ctx, win, tabList, pages, jump)
    local flags = ctx.rt._flags
    local veil = new("TextButton", { Parent = win, Size = UDim2.fromScale(1,1), BackgroundColor3 = black, BackgroundTransparency = 0.45, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 28 })
    local panel = new("Frame", { Parent = veil, Active = true, AnchorPoint = Vector2.new(0.5,0), ZIndex = 2 }, {corner(9)})
    local input = new("TextBox", { Parent = panel, Position = UDim2.fromOffset(16,0), Size = UDim2.new(1,-68,0,50), BackgroundTransparency = 1, Text = "", ClearTextOnFocus = false, PlaceholderColor3 = colors.faint, TextColor3 = colors.on, TextXAlignment = Enum.TextXAlignment.Left, Font = fn, TextSize = 15, ZIndex = 3 })
    applyFont(input)
    local close = new("TextButton", { Parent = panel, Position = UDim2.new(1,-48,0,2), Size = UDim2.fromOffset(46,46), Text = "×", TextSize = 20, TextColor3 = colors.dim, BackgroundTransparency = 1, ZIndex = 3 })
    local divider = new("Frame", { Parent = panel, Position = UDim2.fromOffset(0,50), Size = UDim2.new(1,0,0,1), ZIndex = 3 })
    local list = new("ScrollingFrame", { Parent = panel, Position = UDim2.fromOffset(6,57), Size = UDim2.new(1,-12,1,-64), BackgroundTransparency = 1, ScrollBarThickness = 3, ScrollBarImageColor3 = colors.faint, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 3 })
    local empty = txt(list, { Size = UDim2.new(1,0,0,60), TextSize = 13, TextColor3 = colors.dim, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
    local results, rows, selected, pinned = {}, {}, 1, false
    local height = ctx.touch and 52 or 46
    -- CanvasPosition uses screen pixels even when the panel has a UIScale.
    local function scaledHeight()
        return math.max(1, height * win.AbsoluteSize.Y / ctx.root.Size.Y.Offset)
    end
    local function hide()
        veil.Visible = false
        ctx.cancelCapture()
        if input:IsFocused() then input:ReleaseFocus() end
    end
    local function go(index)
        local item = results[index]
        if not item or not veil.Visible then return end
        hide()
        jump(item)
    end
    local function slot(index) return (index - 1) % 8 + 1 end
    local function highlight(index, scroll)
        if not results[index] then return end
        local previous = rows[slot(selected)]
        if previous then previous.button.BackgroundTransparency = 1 end
        selected = index
        local current = rows[slot(index)]
        if current and current.index == index then current.button.BackgroundTransparency = 0 end
        if scroll then
            local step = scaledHeight()
            local top = (index - 1) * step
            local bottom = top + step - list.AbsoluteSize.Y
            list.CanvasPosition = Vector2.new(0,math.clamp(list.CanvasPosition.Y,math.clamp(bottom,0,top),top))
        end
    end
    local refresh
    local function makeResult()
        local button = new("TextButton", { Parent = list, Size = UDim2.new(1,-4,0,height-2), Text = "", AutoButtonColor = false, BackgroundTransparency = 1, ZIndex = 4 }, {corner(6)})
        local label = txt(button, { Position = UDim2.fromOffset(10,4), Size = UDim2.new(1,-60,0,20), TextSize = 14, TextColor3 = colors.on, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5 })
        local subtitle = txt(button, { Position = UDim2.fromOffset(10,24), Size = UDim2.new(1,-60,0,16), TextSize = 12, TextColor3 = colors.faint, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5 })
        local star = new("TextButton", { Parent = list, Size = UDim2.fromOffset(44,height-2), BackgroundTransparency = 1, TextSize = 19, Font = fn, ZIndex = 6 })
        local row = {button=button, label=label, subtitle=subtitle, star=star, index=0}
        if not ctx.touchOnly then
            local key = makeKeyButton(ctx,list,-48)
            row.key = key
            key.Size = UDim2.fromOffset(76,28)
            key.Activated:Connect(function()
                local item = results[row.index]
                if not item or not item.bind then return end
                if input:IsFocused() then input:ReleaseFocus() end
                ctx.capture(item.bind)
            end)
            key.MouseLeave:Connect(function()
                local item = results[row.index]
                local b = item and item.bind
                if b then b.paint(key) end
            end)
        end
        button.Activated:Connect(function() go(row.index) end)
        button.MouseEnter:Connect(function() if not ctx.touchOnly then highlight(row.index,false) end end)
        star.Activated:Connect(function()
            local item = results[row.index]
            if not item then return end
            if flags[item.key] then flags[item.key] = nil else flags[item.key] = true end
            ctx.changed()
            refresh(true)
        end)
        return row
    end
    -- Six visible rows plus one spare at each edge, independent of result count.
    local firstRow = 0
    local function paintRows(force)
        if not veil.Visible then return end
        local first = math.clamp(math.floor(list.CanvasPosition.Y / scaledHeight()),1,math.max(1,#results-7))
        if first == firstRow and not force then return end
        firstRow = first
        for i = first, math.min(first+7,#results) do
            local k, item = slot(i), results[i]
            local row = rows[k] or makeResult()
            rows[k], row.index = row, i
            local y = (i-1)*height
            row.button.Position, row.star.Position = UDim2.fromOffset(0,y), UDim2.new(1,-48,0,y)
            local saved = flags[item.key] == true
            row.button.Visible, row.star.Visible = true, true
            row.button.BackgroundColor3 = ctx.theme.sel
            row.button.BackgroundTransparency = i == selected and 0 or 1
            row.label.Text, row.subtitle.Text = item.title, item.path
            if row.key then
                local b = item.bind
                row.key.Visible = b ~= nil
                row.label.Size = UDim2.new(1,b and -140 or -60,0,20)
                row.subtitle.Size = UDim2.new(1,b and -140 or -60,0,16)
                if b then
                    row.key.Position = UDim2.new(1,-48,0,y+height/2-1)
                    b.paint(row.key)
                end
            end
            row.star.Text, row.star.TextColor3 = saved and "★" or "☆", saved and ctx.acc or colors.faint
        end
        for i = #results+1,#rows do
            rows[i].button.Visible, rows[i].star.Visible = false,false
            if rows[i].key then rows[i].key.Visible = false end
        end
    end
    list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
        if veil.Visible then ctx.cancelCapture(); paintRows() end
    end)
    list:GetPropertyChangedSignal("AbsoluteSize"):Connect(paintRows)
    refresh = function(keepPosition)
        if not veil.Visible then return end
        local q = string.lower(input.Text):match("^%s*(.-)%s*$")
        table.clear(results)
        local function add(item)
            if pinned and not flags[item.key] then return end
            if q == "" or item.text:find(q,1,true) then table.insert(results,item) end
        end
        for _, t in ipairs(tabList) do
            if not t.btn.Visible then continue end
            add(t.entry)
            for _, g in ipairs(pages[t.name].groups) do
                if g.removed or not g.card.Visible then continue end
                for _, e in ipairs(g.entries) do
                    if e.r.Parent and e.r.Visible then add(e) end
                end
            end
        end
        selected = keepPosition and math.clamp(selected,1,math.max(1,#results)) or 1
        empty.Visible = #results == 0
        empty.Text = pinned and q == "" and "Use the star in Search to save a favorite." or "No results found"
        list.CanvasSize = UDim2.fromOffset(0, #results*height)
        if not keepPosition then list.CanvasPosition = Vector2.zero end
        paintRows(true)
    end
    function ctx.sizePalette()
        local size = ctx.root.Size
        local w, h = size.X.Offset, size.Y.Offset
        local top = math.min(48,math.floor(h*0.07))
        if ctx.touch and UIS.OnScreenKeyboardVisible then
            h = ctx.availableHeight()
            top = 8
        end
        panel.Size = UDim2.fromOffset(math.min(472,w-20), math.clamp(h-top-10,132,64+height*6))
        panel.Position = UDim2.new(0.5,0,0,top)
    end
    function ctx.palette(onlyFavorites)
        ctx.closeDrops()
        pinned = onlyFavorites
        panel.BackgroundColor3, divider.BackgroundColor3 = ctx.theme.box, ctx.theme.line
        input.PlaceholderText = pinned and "Search favorites" or "Search features and settings"
        input.Text = ""
        veil.Visible = true
        ctx.sizePalette()
        refresh()
        if not ctx.touchOnly then input:CaptureFocus() end
    end
    function ctx.paletteKey(key)
        if not veil.Visible then return false end
        if key == Enum.KeyCode.Escape then hide()
        elseif key == Enum.KeyCode.Up then highlight(math.max(1,selected-1),true)
        elseif key == Enum.KeyCode.Down then highlight(math.min(#results,selected+1),true)
        elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter then go(selected) end
        return true
    end
    ctx.hidePalette,ctx.refreshPalette = hide,refresh
    input.Focused:Connect(ctx.cancelCapture)
    veil.Activated:Connect(hide)
    close.Activated:Connect(hide)
    input:GetPropertyChangedSignal("Text"):Connect(function() refresh() end)
end

local Library = {}

local function readConfig(path)
    if not (isfile and readfile) then return nil, false end
    local ok, data = pcall(function()
        if isfile(path) then return HttpService:JSONDecode(readfile(path)) end
    end)
    if not ok or (data ~= nil and type(data) ~= "table") then
        warn("[nsmw/ui] Cannot read " .. path .. "; keeping existing file.")
        return nil, false
    end
    return data, true
end

local function writeConfig(path, data)
    if not writefile then return false end
    local ok, err = pcall(function()
        if makefolder and isfolder and not isfolder("NSMW_UI") then makefolder("NSMW_UI") end
        writefile(path, HttpService:JSONEncode(data))
    end)
    if not ok then warn("[nsmw/ui] Cannot save " .. path .. ": " .. tostring(err)) end
    return ok
end

function Library.new(opts)
    opts = type(opts) == "table" and opts or {}
    local brandTitle = tostring(opts.title or "NSMW")
    local gameName = brandTitle:match("·%s*(.+)$") or brandTitle:match("[|%-]%s*(.+)$") or brandTitle
    local toggleKeys = { "RightShift", "Insert", "End", "RightControl", "K", "F4", "U" }
    local configPath = tostring(opts.config_path or "NSMW_UI/config.json")
    local toggleKey = keyFromName(opts.toggle_key) or Enum.KeyCode.RightShift
    local touch = UIS.TouchEnabled or opts.mobile == true
    local touchOnly = (touch and not UIS.KeyboardEnabled) or opts.mobile == true

    local rt = { _flags = {}, _byFlag = {}, _allToggles = {}, _autosave = true, _unloaded = false, _notifyOff = false, _animating = false }
    local conns = {}
    local function connect(signal, fnRef)
        local c = signal:Connect(fnRef)
        conns[#conns + 1] = c
        return c
    end

    local saved, canSave = readConfig(configPath)
    local shared, canShare = readConfig(preferencePath)
    if saved and saved.__autosave == false then
        rt._autosave = false
    elseif saved then
        for k, val in pairs(saved) do
            if type(k) == "string" and k:sub(1, 2) ~= "__" then rt._flags[k] = val end
        end
    end
    loadPreferences(rt._flags, shared)
    local flags = rt._flags
    local theme = themeAlias[flags.UI_Bg] or flags.UI_Bg
    flags.UI_Bg = themes[theme] and theme or "Obsidian"
    if not accents[flags.UI_Accent] or not (shared or saved or {}).UI_Accent then flags.UI_Accent = themes[flags.UI_Bg].acc end
    if not table.find(animOrder, flags.UI_Animation) then flags.UI_Animation = "Smooth" end
    flags.UI_Scale = math.clamp(flags.UI_Scale, 65, 140)
    flags.UI_Alpha = math.clamp(flags.UI_Alpha, 0, 50)
    if not opts.toggle_key then toggleKey = keyFromName(flags.NSMW_UI_ToggleKey) or toggleKey end
    flags.NSMW_UI_ToggleKey = toggleKey.Name

    local showFab = touchOnly or rt._flags.NSMW_UI_Floating == true
    local saveQueued
    function rt:_save(force)
        if not (force or rt._autosave) then return false end
        local data, prefs = splitConfig(flags, rt._autosave)
        for key, value in pairs(prefs) do
            if not shared or shared[key] ~= value then
                if not canShare or not writeConfig(preferencePath, prefs) then
                    -- Keep the previous per-game preferences if migration cannot finish.
                    for k, v in pairs(prefs) do data[k] = v end
                else
                    shared = prefs
                end
                break
            end
        end
        return canSave and writeConfig(configPath, data) and shared ~= nil
    end
    local function markChanged()
        if not rt._autosave or saveQueued then return end
        saveQueued = task.delay(0.6, function() saveQueued = nil; if not rt._unloaded then rt:_save() end end)
    end
    function rt:set_autosave(on) rt._autosave = on == true; if rt._autosave then rt:_save(true) elseif canSave then writeConfig(configPath, { __autosave = false }) end end
    function rt:get_autosave() return rt._autosave end
    function rt:save_now() return rt:_save(true) end
    function rt:reset_config()
        if saveQueued then task.cancel(saveQueued); saveQueued = nil end
        return canSave and writeConfig(configPath, { __autosave = rt._autosave })
    end
    function rt:load() return self._flags end
    function rt:set_notifications(on) rt._notifyOff = on == false end

    local densityModes = { "Auto", "Compact", "Comfortable" }
    local density = table.find(densityModes,rt._flags.NSMW_UI_Density) and rt._flags.NSMW_UI_Density or "Auto"
    flags.NSMW_UI_Density = density
    local rowH = rowHeight(density,touch)
    local ctx = { rt = rt, acc = accents.White, theme = themes.Obsidian, touch = touch, rowH = rowH, touchOnly = touchOnly, changed = markChanged, binds = {}, valTexts = {}, marks = {}, drag = nil, openDrop = nil, capturing = nil, reflow = nil }
    local animMul = 1
    setupBindings(ctx,keyFromName(opts.toggle_key) or Enum.KeyCode.RightShift)
    local function tween(obj, dur, props, style, dir)
        if animMul == 0 or dur == 0 then
            for k, v in pairs(props) do obj[k] = v end
            return
        end
        TweenService:Create(obj, TweenInfo.new(dur * animMul, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props):Play()
    end
    ctx.tween = tween
    local function endSlider()
        if not ctx.drag then return end
        local drag = ctx.drag
        ctx.drag = nil
        drag.finish()
    end
    connect(UIS.InputChanged, function(i)
        if ctx.drag and isMove(i) and sameDrag(ctx.drag.input, i) then ctx.drag.move(i.Position.X) end
    end)
    connect(UIS.InputEnded, function(i) if ctx.drag and i == ctx.drag.input then endSlider() end end)
    connect(UIS.WindowFocusReleased, endSlider)
    local accRefs = {}
    function ctx.onAcc(obj, prop, when, transform)
        accRefs[#accRefs + 1] = { o = obj, p = prop, w = when, transform = transform }
        if not when or when() then obj[prop] = transform and transform(ctx.acc) or ctx.acc end
    end
    function ctx.closeDrops()
        if ctx.openDrop then pcall(ctx.openDrop, false); ctx.openDrop = nil end
    end
    function rt:close_all_dropdowns() ctx.closeDrops() end

    local rw, rh, sideW, headH = 880, 554, 198, 56
    local minW, minH, maxW, maxH = 390, 330, 1300, 860
    do
        local w, h = tonumber(rt._flags.NSMW_UI_W), tonumber(rt._flags.NSMW_UI_H)
        if w and h then rw, rh = math.clamp(math.floor(w), minW, maxW), math.clamp(math.floor(h), minH, maxH) end
    end

    local gui = new("ScreenGui", { Name = "NSMW_Panel", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 100 })
    pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
    gui.Parent = guiParent()
    rt._gui = gui

    local root = new("Frame", { Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(rw, rh), BackgroundTransparency = 1, Visible = false })
    local fit = new("UIScale", { Parent = root })
    local uiMul, collapsed, drawer, inset, twoCols = 1, rt._flags.NSMW_UI_Collapsed == true, false, sideW, true
    local homePos = UDim2.new(0.5,tonumber(rt._flags.NSMW_UI_X) or 0,0.5,tonumber(rt._flags.NSMW_UI_Y) or 0)
    local function savePosition()
        rt._flags.NSMW_UI_X, rt._flags.NSMW_UI_Y = homePos.X.Offset, homePos.Y.Offset
        markChanged()
    end
    local function bounded(pos, w, h)
        local v = gui.AbsoluteSize
        local dx, dy = math.max(0, (v.X - w) / 2 - 6), math.max(0, (v.Y - h) / 2 - 6)
        return UDim2.new(0.5, math.clamp((pos.X.Scale - 0.5) * v.X + pos.X.Offset, -dx, dx), 0.5, math.clamp((pos.Y.Scale - 0.5) * v.Y + pos.Y.Offset, -dy, dy))
    end
    local function refit()
        if rt._unloaded then return end
        local v = gui.AbsoluteSize
        if v.X < 48 or v.Y < 48 then return end
        local w, h, sc, narrow, left, two = layout(v.X, v.Y, rw, rh, touchOnly, uiMul, collapsed)
        drawer, inset, twoCols = narrow, left, two
        fit.Scale = sc
        root.Size = UDim2.fromOffset(w, h)
        homePos = bounded(homePos, w * sc, h * sc)
        root.Position = homePos
        if ctx.reflow then ctx.reflow() end
    end
    connect(gui:GetPropertyChangedSignal("AbsoluteSize"), refit)
    refit()
    function rt:set_ui_scale(pct)
        local v = tonumber(pct) or 100
        uiMul = math.clamp(v <= 1.5 and v or v / 100, 0.6, 1.5)
        refit()
    end

    local body = new("Frame", { Name = "Body", Parent = root, AnchorPoint = Vector2.new(0.5,0.5), Position = UDim2.fromScale(0.5,0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
    local pop = new("UIScale", { Parent = body })
    local win = new("Frame", { Parent = body, Size = UDim2.fromScale(1, 1), BackgroundColor3 = colors.win, ClipsDescendants = true, ZIndex = 1 }, { corner(10) })
    local winStroke = stroke(win, rgb(38, 38, 38), 1)
    local themeCards, themeStrokes, themeFields = {}, { winStroke }, {}
    -- Paged grids replace their buttons on each filter change.
    local inlineFields, selectedFields = {}, {}
    function rt:select_inline(widget, active)
        if active == (selectedFields[widget] ~= nil) then return end
        selectedFields[widget] = active or nil
        widget.BackgroundColor3 = active and ctx.acc or ctx.theme.field
        widget.TextColor3 = active and contrastText(ctx.acc) or colors.on
    end
    function rt:style_inline(widget)
        local label = widget:IsA("TextLabel")
        widget.BorderSizePixel = 0
        widget.TextSize = 13
        widget.TextColor3 = label and colors.dim or colors.on
        widget.ZIndex = 5
        applyFont(widget)
        if label then return end
        if widget:IsA("TextBox") then widget.PlaceholderColor3 = colors.faint end
        local size = widget.Size
        widget.Size = UDim2.new(size.X.Scale, size.X.Offset, 0, math.max(size.Y.Offset, touch and 44 or 28))
        widget.BackgroundColor3 = ctx.theme.field
        corner(5).Parent = widget
        inlineFields[widget] = stroke(widget, ctx.theme.line)
        widget.Destroying:Connect(function() inlineFields[widget], selectedFields[widget] = nil, nil end)
        new("UIPadding", { Parent = widget, PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) })
    end
    function ctx.onField(f, st)
        themeFields[#themeFields + 1] = f
        if st then themeStrokes[#themeStrokes + 1] = st end
        f.BackgroundColor3 = ctx.theme.field
        if st then st.Color = ctx.theme.line end
    end

    local bgImg = new("ImageLabel", { Parent = win, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, ImageTransparency = 1, ZIndex = 1 }, { corner(10) })
    local panelImage = false
    local side, searchBox, searchSt, pillGui, pillStroke, ind, sideLine, headLine
    local function applyTheme(name, withAccent, initial)
        local key = themeAlias[name] or name
        local th = themes[key] or themes.Obsidian
        ctx.theme = th
        win.BackgroundColor3 = th.win
        if side then side.BackgroundColor3 = th.side end
        if ind then ind.BackgroundColor3 = th.sel end
        if sideLine then sideLine.BackgroundColor3 = th.line end
        if headLine then headLine.BackgroundColor3 = th.line end
        if searchBox then searchBox.BackgroundColor3 = th.field end
        if searchSt then searchSt.Color = th.line end
        if pillGui then pillGui.BackgroundColor3 = th.box end
        if pillStroke then pillStroke.Color = th.line end
        for field, border in pairs(inlineFields) do
            if field.Parent then field.BackgroundColor3, border.Color = selectedFields[field] and ctx.acc or th.field, th.line end
        end
        for i = #themeCards, 1, -1 do
            if themeCards[i].Parent then themeCards[i].BackgroundColor3 = th.box else table.remove(themeCards, i) end
        end
        for i = #themeFields, 1, -1 do
            if themeFields[i].Parent then themeFields[i].BackgroundColor3 = th.field else table.remove(themeFields, i) end
        end
        for i = #themeStrokes, 1, -1 do
            if themeStrokes[i].Parent then themeStrokes[i].Color = th.line else table.remove(themeStrokes, i) end
        end
        if withAccent and th.acc and rt.set_accent then rt:set_accent(th.acc) end
        if not initial and themes[key] and flags.UI_Bg ~= key then flags.UI_Bg = key; markChanged() end
    end
    function rt:theme_names() return table.clone(themeOrder) end
    function rt:background_names() return table.clone(themeOrder) end
    function rt:set_theme(name) applyTheme(name, true) end
    function rt:set_background(name) applyTheme(name, false) end
    function rt:set_bg_image(asset) bgImg.Image = asset or ""; bgImg.ImageTransparency = (panelImage and asset) and 0.9 or 1 end
    function rt:set_panel_image(on) panelImage = on == true; bgImg.ImageTransparency = (panelImage and bgImg.Image ~= "") and 0.9 or 1 end
    function rt:set_glow() end
    function rt:set_panel_alpha(pct)
        local v = tonumber(pct) or 0
        win.BackgroundTransparency = math.clamp(v < 1 and v or v / 100, 0, 0.6)
    end
    function rt:set_anim_speed(mode) animMul = (mode == "Fast" and 0.6) or (mode == "Slow" and 1.4) or (mode == "Off" and 0) or 1 end
    function rt:anim_names() return table.clone(animOrder) end

    local shade = new("TextButton", { Parent = win, Size = UDim2.fromScale(1, 1), BackgroundColor3 = black, BackgroundTransparency = 0.45, AutoButtonColor = false, Text = "", Visible = false, ZIndex = 21 })
    side = new("Frame", { Parent = win, Size = UDim2.new(0, sideW, 1, 0), BackgroundColor3 = colors.side, Active = true, ZIndex = 22 }, { corner(9) })
    sideLine = new("Frame", { Parent = win, Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = colors.line, ZIndex = 23 })
    ctx.root = root
    function ctx.availableHeight()
        local h = root.Size.Y.Offset
        if not touch or not UIS.OnScreenKeyboardVisible or win.AbsoluteSize.Y <= 0 then return h end
        return math.clamp((UIS.OnScreenKeyboardPosition.Y-win.AbsolutePosition.Y)*h/win.AbsoluteSize.Y,144,h)
    end
    ctx.backdrop = new("TextButton", { Parent = win, Size = UDim2.fromScale(1,1), BackgroundColor3 = black, Text = "", Visible = false, AutoButtonColor = false, ZIndex = 25 })
    ctx.backdrop.Activated:Connect(ctx.closeDrops)

    local gameIcon = game.GameId > 0 and ("rbxthumb://type=GameIcon&id=" .. game.GameId .. "&w=150&h=150") or opts.icon_asset or opts.logo_asset
    local function addGameIcon(parent, pos, size, z)
        local box = new("Frame", { Name = "GameIcon", Parent = parent, Position = pos, Size = UDim2.fromOffset(size,size), BackgroundTransparency = 1, ZIndex = z })
        local fallback = txt(box, { Size = UDim2.fromScale(1,1), Text = "N", Font = fnk, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = z })
        if gameIcon then
            local image = new("ImageLabel", { Parent = box, Size = UDim2.fromScale(1,1), BackgroundTransparency = 1, Image = gameIcon, ScaleType = Enum.ScaleType.Crop, ZIndex = z+1 }, { corner(8) })
            local function loaded() fallback.Visible = not image.IsLoaded end
            image:GetPropertyChangedSignal("IsLoaded"):Connect(loaded)
            loaded()
        end
        return box
    end
    local navY = 68
    local brand = new("Frame", { Parent = side, Size = UDim2.new(1,0,0,navY), BackgroundTransparency = 1, ZIndex = 4 })
    local sidebarIcon = addGameIcon(side, UDim2.fromOffset(16,15), 36, 5)
    txt(brand, { Position = UDim2.fromOffset(62, 15), Size = UDim2.fromOffset(sideW - 76, 20), Text = "NatsumiWorld", Font = fnb, TextSize = 15, TextColor3 = white, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4 })
    local subLbl = txt(brand, { Position = UDim2.fromOffset(62, 35), Size = UDim2.fromOffset(sideW - 76, 15), Text = gameName, Font = fn, TextSize = 12, TextColor3 = colors.dim, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4 })
    ctx.onAcc(subLbl, "TextColor3", nil, function(c) return c:Lerp(colors.dim, 0.55) end)

    local navHold = new("ScrollingFrame", { Parent = side, Position = UDim2.fromOffset(0, navY), Size = UDim2.new(1, 0, 1, -navY - 8), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 3 })
    local navH = touch and 44 or 36
    ind = new("Frame", { Parent = navHold, Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(sideW - 28, navH), BackgroundColor3 = colors.sel, ZIndex = 3, Visible = false }, { corner(7) })
    local indBar = new("Frame", { Parent = ind, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0), Size = UDim2.fromOffset(3, 18), BackgroundColor3 = ctx.acc, BorderSizePixel = 0, ZIndex = 4 }, { corner(2) })
    ctx.onAcc(indBar, "BackgroundColor3")

    local head = new("Frame", { Parent = win, Position = UDim2.fromOffset(sideW + 1, 0), Size = UDim2.new(1, -sideW - 1, 0, headH), BackgroundTransparency = 1, ZIndex = 3 })
    headLine = new("Frame", { Parent = win, Position = UDim2.fromOffset(sideW + 1, headH), Size = UDim2.new(1, -sideW - 1, 0, 1), BackgroundColor3 = rgb(32, 32, 32), BorderSizePixel = 0, ZIndex = 3 })
    local pageTitle = txt(head, { Position = UDim2.fromOffset(52, 0), Size = UDim2.new(1, -320, 1, 0), Text = "", Font = fnb, TextSize = 17, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = colors.on, ZIndex = 4 })

    searchBox = new("TextButton", { Parent = head, AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = colors.field, Text = "", AutoButtonColor = false, ZIndex = 4 }, { corner(6) })
    searchSt = stroke(searchBox, colors.fieldLine, 1)
    local searchTitle = txt(searchBox, { Position = UDim2.fromOffset(34,0), Size = UDim2.new(1,-40,1,0), Text = "Search", TextSize = 13, TextColor3 = colors.dim, ZIndex = 5 })
    local shortcut = txt(searchBox, { Size = UDim2.new(1,-10,1,0), Text = "Ctrl K", TextSize = 12, TextColor3 = colors.faint, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })
    searchBox.MouseEnter:Connect(function() tween(searchSt, 0.14, { Color = ctx.theme.line:Lerp(white,0.13) }) end)
    searchBox.MouseLeave:Connect(function() tween(searchSt, 0.14, { Color = ctx.theme.line }) end)

    local winBtnSz = touch and 42 or 32
    local function makeWinBtn(xOffset, glyph, hoverCol)
        local b = new("TextButton", { Parent = head, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, xOffset, 0.5, 0), Size = UDim2.fromOffset(winBtnSz, winBtnSz), BackgroundColor3 = hoverCol or colors.sel, BackgroundTransparency = 1, AutoButtonColor = false, Text = glyph, Font = fnb, TextSize = touchOnly and 17 or 14, TextColor3 = colors.dim, ZIndex = 5 }, { corner(6) })
        applyFont(b, Enum.FontWeight.SemiBold)
        b.MouseEnter:Connect(function() tween(b, 0.14, { TextColor3 = hoverCol or ctx.acc, BackgroundTransparency = 0.82 }) end)
        b.MouseLeave:Connect(function() tween(b, 0.18, { TextColor3 = colors.dim, BackgroundTransparency = 1 }) end)
        return b
    end
    local closeBtn, minBtn = makeWinBtn(-6, "×", rgb(235, 80, 90)), makeWinBtn(-8 - winBtnSz, "–")
    local menu = makeWinBtn(0, "")
    menu.AnchorPoint, menu.Position = Vector2.new(0,0.5), UDim2.new(0,6,0.5,0)
    for y = -5,5,5 do
        new("Frame", { Parent = menu, AnchorPoint = Vector2.new(0.5,0.5), Position = UDim2.new(0.5,0,0.5,y), Size = UDim2.fromOffset(16,2), BackgroundColor3 = colors.dim, ZIndex = 6 }, { corner(1) })
    end
    local lens = new("Frame", { Parent = searchBox, Size = UDim2.new(0,34,1,0), BackgroundTransparency = 1, ZIndex = 6 })
    local ring = new("Frame", { Parent = lens, Position = UDim2.new(0.5,-7,0.5,-7), Size = UDim2.fromOffset(11,11), BackgroundTransparency = 1, ZIndex = 7 }, { corner("full") })
    stroke(ring, colors.dim, 1.5)
    new("Frame", { Parent = lens, Position = UDim2.new(0.5,2,0.5,4), Size = UDim2.fromOffset(6,2), Rotation = 45, BackgroundColor3 = colors.dim, ZIndex = 7 }, { corner(1) })
    local keyHint = txt(head, { AnchorPoint = Vector2.new(1,0.5), Size = UDim2.fromOffset(76,22), Text = toggleKey.Name, TextColor3 = colors.faint, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })
    local function headerLayout()
        local width = root.Size.X.Offset - inset
        local compact = width < 490
        local right = 14 + winBtnSz * 2
        local sw = compact and winBtnSz or 184
        searchBox.Position = UDim2.new(1,-right,0.5,0)
        searchBox.Size = UDim2.fromOffset(sw, winBtnSz)
        searchTitle.Visible, shortcut.Visible = not compact, not compact and not touchOnly
        lens.Size = UDim2.new(0,compact and sw or 34,1,0)
        keyHint.Visible = not touchOnly and width >= 600
        keyHint.Position = UDim2.new(1,-right-sw-10,0.5,0)
        pageTitle.Size = UDim2.new(1,-right-sw-64-(keyHint.Visible and 86 or 0),1,0)
    end
    local function closeDrawer()
        shade.Visible, side.Visible = false, inset > 0
    end
    shade.Activated:Connect(closeDrawer)
    menu.Activated:Connect(function()
        ctx.closeDrops()
        if drawer then
            shade.Visible, side.Visible = true, true
            side.Position = UDim2.fromOffset(-24,0)
            tween(side,0.16,{Position=UDim2.new()})
        else
            collapsed = not collapsed
            rt._flags.NSMW_UI_Collapsed = collapsed
            markChanged()
            refit()
        end
    end)

    local function action(symbol, name)
        local btn = new("TextButton", { Parent = side, Size = UDim2.new(1,-20,0,navH), BackgroundColor3 = white, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 5 }, {corner(6)})
        txt(btn, { Size = UDim2.new(0,40,1,0), Text = symbol, TextColor3 = colors.dim, TextXAlignment = Enum.TextXAlignment.Center, TextSize = 18, ZIndex = 6 })
        txt(btn, { Name = "Caption", Position = UDim2.fromOffset(40,0), Size = UDim2.new(1,-44,1,0), Text = name, TextSize = 13, TextColor3 = colors.dim, ZIndex = 6 })
        btn.MouseEnter:Connect(function() tween(btn,0.12,{BackgroundTransparency=0.94}) end)
        btn.MouseLeave:Connect(function() tween(btn,0.12,{BackgroundTransparency=1}) end)
        return btn
    end
    local favorites = action("☆", "Favorites")
    local densityBtn = action("≡", "Density · " .. density)
    local discord = action("↗", "Discord")
    function rt:copy_discord()
        local ok = type(setclipboard) == "function" and pcall(setclipboard, "https://discord.gg/nsmw")
        rt:notify({ title = "NatsumiWorld", text = ok and "Copied discord.gg/nsmw" or "discord.gg/nsmw", duration = 2 })
    end
    discord.Activated:Connect(function() rt:copy_discord() end)
    local tip = new("TextLabel", { Parent = gui, Size = UDim2.fromOffset(242, 30), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = colors.field, TextWrapped = true, TextSize = 13, TextColor3 = colors.on, Font = fn, Visible = false, ZIndex = 240 }, { corner(7) })
    new("UIPadding", { Parent = tip, PaddingTop = UDim.new(0,8), PaddingBottom = UDim.new(0,8), PaddingLeft = UDim.new(0,10), PaddingRight = UDim.new(0,10) })
    ctx.onField(tip, stroke(tip, colors.fieldLine))
    local hintRow
    local function hideTip() hintRow, tip.Visible = nil, false end
    function ctx.hint(rowObj, desc)
        if not desc or tostring(desc) == "" then return end
        local function show(x, y)
            if not root.Visible or not rowObj.Parent or ctx.drag then return end
            hintRow, tip.Text, tip.Visible = rowObj, tostring(desc), true
            local v, s = gui.AbsoluteSize, tip.AbsoluteSize
            tip.Position = UDim2.fromOffset(math.clamp(x + 8, 6, math.max(6,v.X-s.X-6)), math.clamp(y - s.Y - 14, 6, math.max(6,v.Y-s.Y-6)))
        end
        if not touchOnly then
            rowObj.MouseEnter:Connect(function(x, y)
                hintRow = rowObj
                task.delay(0.4, function() if hintRow == rowObj then show(x,y) end end)
            end)
            rowObj.MouseLeave:Connect(function() if hintRow == rowObj then hideTip() end end)
        end
        if touch then
            rowObj.TouchLongPress:Connect(function(points, state)
                if state == Enum.UserInputState.Begin and points[1] then show(points[1].X,points[1].Y)
                elseif hintRow == rowObj then hideTip() end
            end)
        end
    end

    local toastHold = new("Frame", { Parent = gui, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(270, 400), BackgroundTransparency = 1, ZIndex = 300 })
    new("UIListLayout", { Parent = toastHold, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Right })

    local toastN = 0
    function rt:notify(msg)
        if type(msg) ~= "table" or msg.allow == false or rt._notifyOff then return end
        toastN += 1
        local slot = new("Frame", { Parent = toastHold, LayoutOrder = toastN, Size = UDim2.fromOffset(270, 58), BackgroundTransparency = 1, ZIndex = 300 })
        local t = new("Frame", { Parent = slot, Position = UDim2.fromOffset(290, 0), Size = UDim2.fromScale(1, 1), BackgroundColor3 = ctx.theme.box, ZIndex = 300 }, { corner(9) })
        stroke(t, ctx.theme.line, 1)
        addGameIcon(t, UDim2.fromOffset(14,13), 32, 301)
        local tx = 56
        txt(t, { Position = UDim2.fromOffset(tx, 10), Size = UDim2.new(1, -(tx + 34), 0, 17), Text = tostring(msg.title or msg.Title or brandTitle), Font = fnb, TextSize = 13, TextColor3 = colors.text, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 301 })
        local dismiss = new("TextButton", { Parent = t, Position = UDim2.new(1,-34,0,0), Size = UDim2.fromOffset(34,34), BackgroundTransparency = 1, Text = "×", TextSize = 17, TextColor3 = colors.dim, ZIndex = 303 })
        dismiss.Activated:Connect(function() slot:Destroy() end)
        local message = tostring(msg.text or msg.content or msg.Content or msg.description or "")
        local bounds = game:GetService("TextService"):GetTextSize(message, 13, fn, Vector2.new(270 - tx - 14, 1000))
        slot.Size = UDim2.fromOffset(270, math.max(58, 46 + bounds.Y))
        txt(t, { Position = UDim2.fromOffset(tx, 28), Size = UDim2.new(1, -(tx + 10), 1, -36), Text = message, Font = fn, TextSize = 13, TextColor3 = colors.dim, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 301 })
        local d = math.max(0.1, tonumber(msg.duration or msg.Duration) or 2.5)
        tween(t, 0.2, { Position = UDim2.fromOffset(0, 0) })
        task.delay(d, function()
            if not slot.Parent then return end
            tween(t, 0.16, { Position = UDim2.fromOffset(290, 0) }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
            if animMul > 0 then task.wait(0.17 * animMul) end
            slot:Destroy()
        end)
    end

    local customSections = type(opts.sections) == "table" and opts.sections or {}
    local sectionOrder, sectionIndex, secLabels = {}, {}, {}
    local pages, tabs, tabList, currentTab = {}, {}, {}, nil
    local content = new("Frame", { Parent = win, BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 2 })
    local function rail() return collapsed and not drawer end
    local function navHint(button, title)
        button.MouseEnter:Connect(function()
            if not rail() then return end
            hintRow, tip.Text, tip.Visible = button, title, true
            tip.Position = UDim2.fromOffset(side.AbsolutePosition.X + side.AbsoluteSize.X + 8, button.AbsolutePosition.Y)
        end)
        button.MouseLeave:Connect(function() if hintRow == button then hideTip() end end)
    end
    navHint(favorites,"Favorites")
    navHint(discord,"Copy Discord invite")
    navHint(densityBtn,"Change row density")
    local densityPicker
    function rt:set_density(mode)
        if not table.find(densityModes,mode) then return end
        ctx.closeDrops()
        density = mode
        rowH = rowHeight(mode,touch)
        ctx.rowH = rowH
        densityBtn.Caption.Text = "Density · " .. mode
        if densityPicker and densityPicker:get_value() ~= mode then densityPicker:set_value(mode, true) end
        for _, p in pairs(pages) do
            for _, g in ipairs(p.groups) do
                if g.removed then continue end
                for _, e in ipairs(g.entries) do
                    if e.extra then e.r.Size = UDim2.new(1,0,0,rowH+e.extra) end
                end
                g.padding.PaddingBottom = UDim.new(0,mode == "Compact" and 6 or 12)
            end
        end
        rt._flags.NSMW_UI_Density = mode
        markChanged()
    end
    function rt:get_density() return density end
    densityBtn.Activated:Connect(function()
        rt:set_density(densityModes[table.find(densityModes,density) % #densityModes + 1])
        if rail() then tip.Text = densityBtn.Caption.Text end
    end)

    local function cardHeight(g)
        local h = g.card.AbsoluteSize.Y
        if h > 0 then return h / fit.Scale end
        local n = 0
        for _, c in ipairs(g.box:GetChildren()) do if c:IsA("GuiObject") and c.Visible then n += 1 end end
        return 34 + n * rowH
    end

    local function rebalancePage(p)
        p.cols[1].Size = twoCols and UDim2.new(0.5,-6,0,0) or UDim2.fromScale(1,0)
        p.cols[2].Visible = twoCols
        local heights, k = { 0, 0 }, 0
        for _, g in ipairs(p.groups) do
            if not g.removed and g.card.Parent then
                k += 1
                local col = twoCols and (g.side or (heights[1] <= heights[2] and 1 or 2)) or 1
                if g.card.Parent ~= p.cols[col] then g.card.Parent = p.cols[col] end
                g.card.LayoutOrder = k
                if g.card.Visible then heights[col] += cardHeight(g) + 10 end
            end
        end
    end

    local function queueRebalance(p)
        if p.pending then return end
        p.pending = true
        task.delay(0.24, function()
            p.pending = false
            if not rt._unloaded and not ctx.openDrop then rebalancePage(p) end
        end)
    end
    function rt:rebalance() for _, pg in pairs(pages) do rebalancePage(pg) end end
    local function positionContent()
        ctx.closeDrops()
        closeDrawer()
        hideTip()
        headerLayout()
        if ctx.sizePalette then ctx.sizePalette() end
        sideLine.Visible = inset > 0
        sideLine.Position = UDim2.fromOffset(inset,0)
        side.Size = UDim2.new(0,rail() and 60 or sideW,1,0)
        brand.Visible = not rail()
        sidebarIcon.Position = rail() and UDim2.fromOffset(12,9) or UDim2.fromOffset(16,15)
        head.Position, head.Size = UDim2.fromOffset(inset,0), UDim2.new(1,-inset,0,headH)
        headLine.Position, headLine.Size = UDim2.fromOffset(inset,headH), UDim2.new(1,-inset,0,1)
        content.Position, content.Size = UDim2.fromOffset(inset,headH+1), UDim2.new(1,-inset,1,-headH-1)
        if pillGui then pillGui.Position = dock(pillGui.Position, gui.AbsoluteSize.Y) end
        rt:rebalance()
    end

    local function secOf(name, secName)
        if #customSections > 0 then
            for si, s in ipairs(customSections) do if s[2][name] then return si, s[2][name], s[1] end end
            return #customSections + 1, 50, secName or "More"
        end
        local sn = tostring(secName or "Main")
        if not sectionIndex[sn] then sectionOrder[#sectionOrder + 1] = sn; sectionIndex[sn] = #sectionOrder end
        return sectionIndex[sn], 0, sn
    end

    local function relayoutNav()
        local list = {}
        local narrow = rail()
        local start = narrow and 54 or navY
        local short = root.Size.Y.Offset < start + 4*navH + 50
        local settings = tabs.Settings
        local pinnedSettings = not short and settings and settings.btn.Visible
        local bottom = short and 8 or navH * (pinnedSettings and 3 or 2) + 16
        navHold.Position = UDim2.fromOffset(0,start)
        navHold.Size = UDim2.new(1,0,1,-start-bottom)
        for _, b in ipairs({favorites,densityBtn,discord}) do b.Caption.Visible = not narrow end
        favorites.Parent, favorites.Position = navHold, UDim2.fromOffset(10,0)
        local size = UDim2.new(1,-20,0,navH)
        ind.Size = size
        for _, lbl in pairs(secLabels) do lbl.Visible = false end
        for _, t in ipairs(tabList) do
            if not t.btn.Visible then continue end
            t.btn.Size, t.label.Visible = size, not narrow
            if pinnedSettings and t == settings then
                t.btn.Parent = side
                t.btn.Position = UDim2.new(0,10,1,-3*navH-8)
            else
                t.btn.Parent = navHold
                t.si, t.pos, t.sLabel = secOf(t.name, t.section)
                list[#list + 1] = t
            end
        end
        table.sort(list, function(a, b)
            if a.si ~= b.si then return a.si < b.si end
            if a.pos ~= b.pos then return a.pos < b.pos end
            return a.idx < b.idx
        end)
        local y, lastSi = navH + 8, nil
        for _, t in ipairs(list) do
            if not narrow and t.si ~= lastSi then
                if lastSi then y += 10 end
                local lbl = secLabels[t.si]
                if not lbl then
                    lbl = txt(navHold, { Size = UDim2.fromOffset(sideW - 36, 16), Text = string.upper(t.sLabel or "Main"), Font = fnb, TextSize = 11, TextColor3 = colors.faint, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4 })
                    secLabels[t.si] = lbl
                end
                lbl.Visible = true
                lbl.Position = UDim2.fromOffset(18, y)
                y += 20
                lastSi = t.si
            end
            t.btn.Position = UDim2.fromOffset(10, y)
            y += navH + 3
        end
        for i,b in ipairs({densityBtn,discord}) do
            b.Parent = short and navHold or side
            b.Position = short and UDim2.fromOffset(10,y+(i-1)*navH) or UDim2.new(0,10,1,-(3-i)*navH-8)
        end
        if currentTab then
            local b = tabs[currentTab].btn
            ind.Parent, ind.Position = b.Parent, b.Position
        end
    end
    function ctx.reflow() positionContent(); relayoutNav() end

    local function selectTab(name, instant)
        closeDrawer()
        hideTip()
        if not tabs[name] or not tabs[name].btn.Visible then return end
        if currentTab == name and not instant then return end
        ctx.cancelCapture()
        endSlider()
        ctx.closeDrops()
        local old = currentTab and pages[currentTab]
        currentTab = name
        if not instant then rt._flags.NSMW_UI_Tab = name; markChanged() end
        for _, t in ipairs({ tabs[name], old and tabs[old.name] }) do
            local on = t.name == name
            local dur = instant and 0 or 0.18
            local ic = on and ctx.acc or rgb(112, 112, 124)
            if dur > 0 then
                tween(t.label, dur, { TextColor3 = on and colors.on or rgb(142, 142, 152) })
                if t.icon then tween(t.icon, dur, { [t.iconProp] = ic }) end
                tween(t.hold, 0.2, { Position = UDim2.new(0, 12, 0.5, 0) })
            else
                t.label.TextColor3 = on and colors.on or rgb(142, 142, 152)
                if t.icon then t.icon[t.iconProp] = ic end
            end
        end
        local t = tabs[name]
        if t then
            ind.Visible = true
            if instant or ind.Parent ~= t.btn.Parent then ind.Parent, ind.Position = t.btn.Parent,t.btn.Position
            else tween(ind, 0.16, { Position = t.btn.Position }) end
        end
        pageTitle.Text = name
        local p = pages[name]
        if not instant then
            pageTitle.TextTransparency = 1
            tween(pageTitle, 0.16, { TextTransparency = 0 })
        end
        if old and old ~= p then old.group.Visible = false end
        if p then
            p.group.Visible = true
            if not instant then
                p.group.Position = UDim2.fromOffset(10, 0)
                tween(p.group, 0.18, { Position = UDim2.new() })
            end
        end
    end

    makePalette(ctx,win,tabList,pages,function(item)
        if not tabs[item.tab].btn.Visible then return end
        selectTab(item.tab)
        local g = item.group
        if not g or g.removed or not g.card.Visible or not item.r.Visible then return end
        if g.folded then g._expand(true) end
        local row, scroll = item.target, g.page.scroll
        task.defer(function()
            if rt._unloaded or not row.Parent or currentTab ~= item.tab then return end
            local top = scroll.CanvasPosition.Y + row.AbsolutePosition.Y - scroll.AbsolutePosition.Y
            scroll.CanvasPosition = Vector2.new(0,math.max(0,top - 54 * fit.Scale))
            if item.inline then
                if row:IsA("TextBox") then row:CaptureFocus() end
                return
            end
            row.BackgroundColor3 = ctx.acc
            row.BackgroundTransparency = 0.85
            task.delay(0.35,function() if row.Parent then tween(row,0.2,{BackgroundTransparency=1}) end end)
        end)
    end)
    local function openPalette(saved)
        ctx.cancelCapture()
        closeDrawer()
        hideTip()
        ctx.palette(saved)
    end
    searchBox.Activated:Connect(function() openPalette(false) end)
    favorites.Activated:Connect(function() openPalette(true) end)
    if touch then
        local function keyboardChanged()
            ctx.sizePalette()
            if ctx.placeDrop then ctx.placeDrop(false) end
        end
        connect(UIS:GetPropertyChangedSignal("OnScreenKeyboardVisible"),keyboardChanged)
        connect(UIS:GetPropertyChangedSignal("OnScreenKeyboardPosition"),keyboardChanged)
    end

    local function makeGroup(p, gTitle, side0)
        local col = side0 == "right" and 2 or side0 == "left" and 1 or p.nextSide
        if side0 ~= "left" and side0 ~= "right" then p.nextSide = (p.nextSide % 2) + 1 end
        p.count += 1

        local card = new("Frame", { Parent = p.cols[twoCols and col or 1], LayoutOrder = p.count, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = ctx.theme.box, ZIndex = 3 }, { corner(8) })
        local cardSt = stroke(card, ctx.theme.line, 1)
        themeCards[#themeCards + 1] = card
        themeStrokes[#themeStrokes + 1] = cardSt
        new("UIListLayout", { Parent = card, SortOrder = Enum.SortOrder.LayoutOrder })

        local hd = new("Frame", { Parent = card, LayoutOrder = 0, Size = UDim2.new(1, 0, 0, touch and 48 or 42), BackgroundTransparency = 1, ZIndex = 4 })
        local ihold = new("Frame", { Parent = hd, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, ZIndex = 5 })

        local gid, low = nil, string.lower(gTitle)
        for _, mp in ipairs(groupIcons) do if low:find(mp[1], 1, true) then gid = "file:" .. mp[2]; break end end
        if gid then
            local gi, gp = makeIcon(ihold, gid, gTitle, 12)
            ctx.onAcc(gi, gp)
        else ihold:Destroy() end
        local left = gid and 38 or 14
        local htl = txt(hd, { Position = UDim2.fromOffset(left, 0), Size = UDim2.new(1, -left-32, 1, 0), Text = gTitle, Font = fnb, TextSize = 15, TextColor3 = colors.on, TextWrapped = true, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5 })
        local fold = new("TextButton", { Parent = hd, Size = UDim2.fromScale(1,1), BackgroundTransparency = 1, Text = "", ZIndex = 8 })
        local caret = txt(fold, { AnchorPoint = Vector2.new(1,0.5), Position = UDim2.new(1,-8,0.5,0), Size = UDim2.fromOffset(16,16), Text = "›", TextColor3 = colors.faint, TextSize = 19, Rotation = 90, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 9 })

        local inner = new("Frame", { Parent = card, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 3 })
        local padding = new("UIPadding", { Parent = inner, PaddingBottom = UDim.new(0, density == "Compact" and 6 or 12), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) })
        new("UIListLayout", { Parent = inner, SortOrder = Enum.SortOrder.LayoutOrder })

        local order, inlineCount = 0, 0
        local path = p.name .. " / " .. gTitle
        local groupKey = path .. ":" .. tostring(p.count)
        local foldKey = "NSMW_UI_Fold:" .. groupKey
        local g = { box = inner, card = card, padding = padding, title = gTitle, rows = 0, removed = false, headUsed = false, _head = hd, _title = htl, _fold = fold, page = p, entries = {}, side = side0 == "left" and 1 or side0 == "right" and 2 or nil }
        g.folded = rt._flags[foldKey] == true
        inner.Visible, caret.Rotation = not g.folded, g.folded and 0 or 90
        function g._expand(on)
            if inner.Visible == on then return end
            inner.Visible, g.folded = on, not on
            rt._flags[foldKey] = not on or nil
            markChanged()
            tween(caret, 0.14, { Rotation = on and 90 or 0 })
        end
        fold.Activated:Connect(function()
            ctx.closeDrops()
            g._expand(not inner.Visible)
        end)
        if not touchOnly then
            card.MouseEnter:Connect(function() tween(cardSt, 0.14, { Color = ctx.theme.line:Lerp(white,0.09) }) end)
            card.MouseLeave:Connect(function() tween(cardSt, 0.16, { Color = ctx.theme.line }) end)
        end
        function g._nextOrder() order += 10; return order end
        function g._row(h)
            local r = new("Frame", { Parent = inner, LayoutOrder = g._nextOrder(), Size = UDim2.new(1, 0, 0, h or rowH), BackgroundTransparency = 1, Active = true, ZIndex = 3 })
            g.rows += 1
            return r
        end
        function g._label(r, title, rightW, on)
            return txt(r, { Size = UDim2.new(1, -(rightW or 30), 1, 0), Text = title, Font = fn, TextSize = 13, TextColor3 = on and colors.on or colors.off, TextWrapped = true, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4 })
        end
        function g._register(r, title, desc, hintTarget, inline)
            local extra = r.Size.Y.Offset > 0 and r.Size.Y.Offset - rowH or nil
            local id = tostring(#g.entries-inlineCount+1)
            if inline then
                inlineCount += 1
                id, extra = "inline:" .. inlineCount, nil
            end
            local key = "NSMW_UI_Fav:" .. groupKey .. ":" .. id .. ":" .. title
            table.insert(g.entries, { r = r, target = hintTarget or r, extra = extra, inline = inline, title = title, path = path, tab = p.name, group = g, key = key, text = string.lower(path .. " " .. title .. " " .. tostring(desc or "")) })
            ctx.hint(hintTarget or r, desc)
        end
        function g:index_inline(widget, title)
            g._register(widget, title, nil, nil, true)
        end

        function g:create_toggle(flag, v) return attachToggle(ctx, g, flag, v) end
        function g:create_slider(flag, v) return attachSlider(ctx, g, flag, v) end
        function g:create_dropdown(flag, v) return attachDropdown(ctx, g, flag, v) end
        function g:create_button(flag, v) return attachButton(ctx, g, flag, v) end
        function g:create_textbox(flag, v) return attachTextbox(ctx, g, flag, v) end
        function g:create_label(flag, v) return attachLabel(ctx, g, flag, v) end
        function g:create_keybind(flag, v) return attachKeybind(ctx, g, flag, v) end
        function g:remove()
            ctx.closeDrops()
            if ctx.capturing and ctx.capturing.group == g then ctx.cancelCapture() end
            for code,b in pairs(ctx.binds) do if b.group == g then ctx.binds[code] = nil end end
            g.removed = true
            card.Visible = false
            card:Destroy()
            table.clear(g.entries)
            ctx.refreshPalette()
            queueRebalance(p)
        end

        local function changed() queueRebalance(p) end
        card:GetPropertyChangedSignal("AbsoluteSize"):Connect(changed)
        card:GetPropertyChangedSignal("Visible"):Connect(changed)
        queueRebalance(p)
        table.insert(p.groups, g)
        return g
    end

    function rt:create_tab(title, iconId, sectionName)
        local name = tostring(title)
        local p = pages[name]
        if not p then
            local idx = #tabList + 1
            local pg = new("Frame", { Parent = content, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 2 })
            local scroll = new("ScrollingFrame", { Parent = pg, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2, ScrollBarImageColor3 = ctx.acc, ScrollBarImageTransparency = 0.3, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 2 })
            ctx.onAcc(scroll, "ScrollBarImageColor3")
            local wrap = new("Frame", { Parent = scroll, Position = UDim2.fromOffset(11, 11), Size = UDim2.new(1, -23, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 2 })
            new("UIPadding", { Parent = wrap, PaddingBottom = UDim.new(0, 12) })
            local cols = {}
            for c = 1, 2 do
                cols[c] = new("Frame", { Parent = wrap, Position = UDim2.new((c - 1) * 0.5, c == 2 and 6 or 0, 0, 0), Size = UDim2.new(0.5, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 2 })
                new("UIListLayout", { Parent = cols[c], Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder })
            end
            p = { group = pg, scroll = scroll, cols = cols, groups = {}, name = name, nextSide = 1, count = 0, iconId = iconId }
            rebalancePage(p)
            scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(hideTip)
            pages[name] = p

            local btn = new("TextButton", { Parent = navHold, Size = UDim2.fromOffset(sideW - 28, navH), BackgroundTransparency = 1, AutoButtonColor = false, Text = "", ZIndex = 5 })
            local hold = new("Frame", { Parent = btn, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(15, 15), BackgroundTransparency = 1, ZIndex = 6 })
            local icon, iconProp = makeIcon(hold, iconId, name, 15)
            local label = txt(btn, { Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -42, 1, 0), Text = name, Font = fn, TextSize = 14, TextColor3 = rgb(142, 142, 152), TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6 })
            local t = { idx = idx, name = name, section = sectionName, btn = btn, label = label, icon = icon, iconProp = iconProp, hold = hold }
            t.entry = { title = name, path = "Tab", tab = name, text = string.lower(name), key = "NSMW_UI_FavTab:" .. name }
            navHint(btn,name)
            tabs[name] = t
            table.insert(tabList, t)
            relayoutNav()

            btn.MouseEnter:Connect(function() if currentTab ~= name then tween(label, 0.14, { TextColor3 = colors.on }); tween(hold, 0.16, { Position = UDim2.new(0, 14, 0.5, 0) }) end end)
            btn.MouseLeave:Connect(function() if currentTab ~= name then tween(label, 0.16, { TextColor3 = rgb(142, 142, 152) }); tween(hold, 0.16, { Position = UDim2.new(0, 12, 0.5, 0) }) end end)
            btn.Activated:Connect(function() selectTab(name) end)
            if not currentTab or rt._flags.NSMW_UI_Tab == name then selectTab(name, true) end
        end

        local tab = {}
        function tab:create_group(gTitle, side0)
            if type(gTitle) == "table" then side0, gTitle = gTitle.side or side0, gTitle.title end
            return makeGroup(p, tostring(gTitle or "Group"), side0)
        end
        function tab:set_enabled(v)
            tabs[name].btn.Visible = v ~= false
            p.disabled = v == false
            if p.disabled and ctx.capturing and ctx.capturing.group.page == p then ctx.cancelCapture() end
            relayoutNav()
            if currentTab == name and v == false then
                ctx.closeDrops()
                endSlider()
                p.group.Visible, ind.Visible, currentTab, pageTitle.Text = false, false, nil, ""
                tabs[name].label.TextColor3 = colors.off
                tabs[name].icon[tabs[name].iconProp] = colors.faint
            end
            if not currentTab then
                for _, t in ipairs(tabList) do if t.btn.Visible then selectTab(t.name, true); break end end
            end
            ctx.refreshPalette()
        end
        function tab:is_enabled() return tabs[name] == nil or tabs[name].btn.Visible end
        return tab
    end

    function rt:accent_names() return table.clone(accentOrder) end
    function rt:accent_color(name) return accents[name] end
    function rt:set_accent(name)
        local c = accents[name]
        if not c then return end
        ctx.acc = c
        for i = #accRefs, 1, -1 do
            local a = accRefs[i]
            if not a.o.Parent then table.remove(accRefs, i)
            elseif not a.w or a.w() then a.o[a.p] = a.transform and a.transform(c) or c end
        end
        local tc = contrastText(c)
        for field in pairs(selectedFields) do field.BackgroundColor3, field.TextColor3 = c, tc end
        for i = #ctx.marks, 1, -1 do if ctx.marks[i].Parent then ctx.marks[i].BackgroundColor3 = tc else table.remove(ctx.marks, i) end end
        for _, t in ipairs(tabList) do if t.icon and t.name == currentTab then pcall(function() t.icon[t.iconProp] = c end) end end
        for i = #ctx.valTexts, 1, -1 do
            local vt = ctx.valTexts[i]
            if not vt.Parent then table.remove(ctx.valTexts, i)
            elseif not vt:IsFocused() then vt.TextColor3 = c:Lerp(white, 0.24) end
        end
    end

    pillGui = new("Frame", { Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -38, 0.5, 0), Size = UDim2.fromOffset(44, 44), BackgroundColor3 = rgb(15, 15, 17), BackgroundTransparency = 0.06, Visible = false, ZIndex = 200 }, { corner(10) })
    local pillSc = new("UIScale", { Parent = pillGui, Scale = 1 })
    local pillBase = touchOnly and 1.05 or 1
    pillStroke = stroke(pillGui, rgb(42, 42, 48), 1)
    addGameIcon(pillGui, UDim2.fromOffset(2,2), 40, 203)
    local pillHit = new("TextButton", { Parent = pillGui, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 205 })

    local open, token, animating = false, 0, false
    local function animTime(x) return math.max(x * animMul, 0.01) end

    function rt:toggle_key_names() return table.clone(toggleKeys) end
    function rt:get_toggle_key() return toggleKey.Name end
    function rt:set_toggle_key(name)
        local k = keyFromName(name)
        if not k or ctx.binds[k] then return end
        toggleKey = k
        rt._flags.NSMW_UI_ToggleKey = k.Name
        markChanged()
        keyHint.Text = toggleKey.Name
    end
    function rt:get_floating_button() return showFab end
    function rt:set_floating_button(on)
        if rt._unloaded then return end
        showFab = touchOnly or on == true
        pillGui.Visible = (not open) and showFab
        if not touchOnly and rt._flags.NSMW_UI_Floating ~= showFab then
            rt._flags.NSMW_UI_Floating = showFab
            markChanged()
        end
    end
    applyTheme(flags.UI_Bg, false, true)
    rt:set_accent(flags.UI_Accent)
    rt:set_anim_speed(flags.UI_Animation)
    rt:set_panel_alpha(flags.UI_Alpha)
    rt:set_ui_scale(flags.UI_Scale)
    if not shared and canShare then markChanged() end

    local confirm = new("TextButton", { Parent = win, Size = UDim2.fromScale(1,1), Text = "", BackgroundColor3 = black, BackgroundTransparency = 0.35, Visible = false, AutoButtonColor = false, ZIndex = 30 })
    do
        local dialog = new("Frame", { Parent = confirm, AnchorPoint = Vector2.new(0.5,0.5), Position = UDim2.fromScale(0.5,0.5), Size = UDim2.fromOffset(276,148), Active = true, ZIndex = 31 }, { corner(9) })
        ctx.onField(dialog, stroke(dialog, ctx.theme.line))
        txt(dialog, { Position = UDim2.fromOffset(16,14), Size = UDim2.new(1,-32,0,24), Text = "Unload NSMW?", Font = fnb, TextSize = 17, ZIndex = 32 })
        txt(dialog, { Position = UDim2.fromOffset(16,40), Size = UDim2.new(1,-32,0,36), Text = "Active toggles will turn off. Minimize to keep them running.", TextWrapped = true, TextColor3 = colors.dim, TextSize = 13, ZIndex = 32 })
        local cancel, unload = makePillButton(ctx, dialog, "Cancel"), makePillButton(ctx, dialog, "Unload")
        cancel.Position, unload.Position = UDim2.new(1,-100,1,-36), UDim2.new(1,-16,1,-36)
        cancel.ZIndex, unload.ZIndex = 32, 32
        cancel.Activated:Connect(function() confirm.Visible = false end)
        unload.Activated:Connect(function() confirm.Visible = false; rt:unload() end)
    end
    local function setOpen(v)
        token += 1
        local my = token
        open = v
        ctx.hidePalette()
        confirm.Visible = false
        hideTip()
        closeDrawer()
        endSlider()
        ctx.closeDrops()
        if not animating and root.Visible then homePos = root.Position end
        animating, rt._animating = true, true

        if animMul == 0 then
            root.Position, pop.Scale, root.Visible, pillGui.Visible, pillSc.Scale = homePos, 1, v, (not v) and showFab, pillBase
            animating, rt._animating = false, false
            return
        end

        if v then
            pillGui.Visible = false
            root.Position, pop.Scale, root.Visible = homePos, 0.975, true
            tween(pop, 0.18, { Scale = 1 })
            task.delay(animTime(0.19), function() if token == my then animating, rt._animating = false, false end end)
        else
            homePos = root.Position
            tween(pop, 0.14, { Scale = 0.975 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
            task.delay(animTime(0.15), function()
                if token ~= my then return end
                root.Visible = false
                if showFab then
                    pillGui.Visible, pillSc.Scale = true, pillBase * 0.9
                    tween(pillSc, 0.18, { Scale = pillBase })
                end
                animating, rt._animating = false, false
            end)
        end
    end

    function rt:toggle() setOpen(not open) end
    function rt:set_open(v) setOpen(v == true) end
    function rt:reset_position()
        homePos = UDim2.fromScale(0.5, 0.5)
        if not animating then tween(root, 0.2, { Position = homePos }) end
        pillGui.Position = UDim2.new(1, -38, 0.5, 0)
        rt._flags.NSMW_UI_FabPos = nil
        savePosition()
    end

    local function confirmUnload()
        ctx.cancelCapture(); ctx.closeDrops(); hideTip(); confirm.Visible = true
    end
    closeBtn.Activated:Connect(confirmUnload)
    minBtn.Activated:Connect(function() setOpen(false) end)

    function rt:create_settings(info)
        local tab = self:create_tab("Settings", "file:config", "System")
        local appearance = tab:create_group("Appearance", "left")
        appearance:create_dropdown("UI_Bg", { title = "Theme", options = self:theme_names(), default = flags.UI_Bg,
            swatch = function(v) return accents[themes[v].acc] end, callback = function(v)
                self:set_theme(v)
                self._byFlag.UI_Accent:set_value(themes[v].acc, true)
            end })
        appearance:create_dropdown("UI_Accent", { title = "Accent Color", options = self:accent_names(), default = flags.UI_Accent,
            swatch = function(v) return accents[v] end, callback = function(v) self:set_accent(v) end })
        appearance:create_slider("UI_Scale", { title = "UI Scale", minimum = touchOnly and 100 or 65, maximum = 140, default = flags.UI_Scale, rounding = true, suffix = "%", callback = function(v) self:set_ui_scale(v) end })
        appearance:create_slider("UI_Alpha", { title = "Transparency", minimum = 0, maximum = 50, default = flags.UI_Alpha, rounding = true, suffix = "%", callback = function(v) self:set_panel_alpha(v) end })
        densityPicker = appearance:create_dropdown({ title = "Density", options = densityModes, default = density, callback = function(v) self:set_density(v) end })
        appearance:create_dropdown("UI_Animation", { title = "Animation", options = self:anim_names(), default = flags.UI_Animation, callback = function(v) self:set_anim_speed(v) end })

        local controls = tab:create_group("Interface", "left")
        controls:create_keybind({ title = "Toggle Keybind", default = self:get_toggle_key(), on_change = function(k) self:set_toggle_key(k) end })
        local floating = controls:create_toggle({ title = "Floating Button", default = showFab, callback = function(v) self:set_floating_button(v) end })
        floating:set_visible(not touchOnly)
        controls:create_button({ title = "Reset Position", button_text = "Reset", callback = function()
            self:reset_position()
            if info.reset_hud then info.reset_hud() end
        end })
        controls:create_label({ title = "Shortcuts", text = touchOnly and "Tap Search to find a feature. Tap the star to save it in Favorites."
            or "Ctrl + U toggles the panel. Ctrl + K opens Search. Select Bind to set a shortcut. Esc cancels. Backspace clears." })

        local about = tab:create_group("About", "right")
        about:create_label({ title = "NatsumiWorld", text = gameName .. "  ·  " .. info.version })
        about:create_label({ title = "Overview", text = info.description })
        if info.notes then about:create_label({ title = "Notes", text = info.notes }) end
        about:create_button({ title = "Discord · discord.gg/nsmw", button_text = "Copy", callback = function() self:copy_discord() end })
        local session = tab:create_group("Session", "right")
        session:create_button({ title = "Unload Hub", button_text = "Unload", callback = confirmUnload })
        return controls
    end

    do
        local dragging, startIn, startPos, dragInp, moved = false, nil, nil, nil, false
        pillHit.InputBegan:Connect(function(i)
            if not isPress(i) then return end
            dragging, startIn, startPos, dragInp, moved = true, i.Position, pillGui.Position, i, false
            tween(pillSc, 0.1, { Scale = pillBase * 0.94 })
        end)
        connect(UIS.InputChanged, function(i)
            if dragging and isMove(i) and sameDrag(dragInp, i) then
                local d = i.Position - startIn
                if d.Magnitude > 6 then moved = true end
                if moved then pillGui.Position = bounded(UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y), 46, 46) end
            end
        end)
        connect(UIS.InputEnded, function(i)
            if dragging and isPress(i) and sameDrag(dragInp, i) then
                dragging, dragInp = false, nil
                tween(pillSc, 0.18, { Scale = pillBase }, Enum.EasingStyle.Quint)
                if not moved then setOpen(true); return end
                local pos = dock(pillGui.Position, gui.AbsoluteSize.Y)
                tween(pillGui, 0.16, { Position = pos })
                rt._flags.NSMW_UI_FabPos = string.format("%f,%d,%f,%d", pos.X.Scale, pos.X.Offset, pos.Y.Scale, pos.Y.Offset)
                markChanged()
            end
        end)
        pillHit.MouseEnter:Connect(function() if pillGui.Visible then tween(pillStroke, 0.15, { Color = ctx.acc }) end end)
        pillHit.MouseLeave:Connect(function() if pillGui.Visible then tween(pillStroke, 0.15, { Color = ctx.theme.line }) end end)
    end

    connect(UIS.InputBegan, function(i, gp)
        if i.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if confirm.Visible then
            if i.KeyCode == Enum.KeyCode.Escape then confirm.Visible = false end
            return
        end
        if ctx.capturing then
            if UIS:GetFocusedTextBox() then ctx.cancelCapture() else ctx.capturing.accept(i.KeyCode) end
            return
        end
        if ctx.paletteKey(i.KeyCode) then return end
        if i.KeyCode == Enum.KeyCode.Escape and (shade.Visible or ctx.openDrop) then closeDrawer(); ctx.closeDrops(); return end
        if UIS:GetFocusedTextBox() then return end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl) then
            if open and not gp and i.KeyCode == Enum.KeyCode.K then openPalette(false) end
            if not gp and i.KeyCode == Enum.KeyCode.U then
                setOpen(not open)
                safeCall(opts.on_panel_shortcut)
                return
            end
            if i.KeyCode ~= Enum.KeyCode.LeftControl and i.KeyCode ~= Enum.KeyCode.RightControl then return end
        end
        if i.KeyCode == toggleKey then setOpen(not open); return end
        if gp or ctx.openDrop or shade.Visible then return end
        local b = ctx.binds[i.KeyCode]
        if b and b.row.Parent and b.row.Visible and b.group.card.Visible and not b.group.page.disabled then
            safeCall(b.fn)
        end
    end)
    connect(UIS.WindowFocusReleased,ctx.cancelCapture)

    do
        local dragging, startIn, startPos, dragInp = false, nil, nil, nil
        new("TextButton", { Parent = head, Position = UDim2.fromOffset(50,0), Size = UDim2.new(1, -50, 1, 0), BackgroundTransparency = 1, Text = "", ZIndex = 3 }).InputBegan:Connect(function(i)
            if isPress(i) then dragging, startIn, startPos, dragInp = true, i.Position, root.Position, i end
        end)
        connect(UIS.InputChanged, function(i)
            if dragging and isMove(i) and sameDrag(dragInp, i) then
                local d = i.Position - startIn
                root.Position = bounded(UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y), root.AbsoluteSize.X, root.AbsoluteSize.Y)
                homePos = root.Position
            end
        end)
        connect(UIS.InputEnded, function(i)
            if dragging and isPress(i) and sameDrag(dragInp,i) then
                dragging, dragInp = false, nil
                if startPos ~= homePos then savePosition() end
            end
        end)
    end

    if not touchOnly then
        local grip = new("TextButton", { Parent = win, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 1, -4), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, Text = "", ZIndex = 20 })
        for k = 0, 2 do new("Frame", { Parent = grip, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -k * 4, 1, 0), Size = UDim2.fromOffset(2, 4 + k * 4), BackgroundColor3 = colors.faint, BorderSizePixel = 0, ZIndex = 21 }) end
        local dragging, startIn, w0, h0, dragInp = false, nil, 0, 0, nil
        grip.InputBegan:Connect(function(i) if isPress(i) then dragging, startIn, w0, h0, dragInp = true, i.Position, root.Size.X.Offset, root.Size.Y.Offset, i end end)
        connect(UIS.InputChanged, function(i)
            if dragging and isMove(i) and sameDrag(dragInp, i) then
                local d = (i.Position - startIn) / math.max(fit.Scale, 0.01)
                rw, rh = math.clamp(math.floor(w0 + d.X * 2), minW, maxW), math.clamp(math.floor(h0 + d.Y * 2), minH, maxH)
                refit()
            end
        end)
        connect(UIS.InputEnded, function(i)
            if dragging and isPress(i) and sameDrag(dragInp, i) then
                dragging, dragInp = false, nil
                rt._flags.NSMW_UI_W, rt._flags.NSMW_UI_H = rw, rh
                savePosition()
                refit()
            end
        end)
    end

    pcall(function()
        local a, b, c, d = tostring(rt._flags.NSMW_UI_FabPos or ""):match("^([%d%.%-]+),([%d%-]+),([%d%.%-]+),([%d%-]+)$")
        if a then pillGui.Position = UDim2.new(tonumber(a), tonumber(b), tonumber(c), tonumber(d)) end
    end)

    refit()
    function rt:unload()
        if rt._unloaded then return end
        if saveQueued and rt._autosave then rt:_save() end
        rt._unloaded, rt._autosave = true, false
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        table.clear(conns)
        for _, m in ipairs(rt._allToggles) do pcall(function() if m:get_value() then m:set_value(false) end end) end
        if opts.on_unload then safeCall(opts.on_unload) end
        setOpen(false)
        task.delay(0.35, function() pcall(function() gui:Destroy() end) end)
    end

    pcall(function() getgenv().nsmwGuiRef = rt end)
    task.spawn(function()
        local recentSplash = false
        pcall(function() local t = getgenv().__NSMW_SPLASH_AT; recentSplash = type(t) == "number" and (os.clock() - t) < 3 end)
        if not recentSplash then
            local sp = new("Frame", { Parent = gui, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 250 })
            local spTitle = txt(sp, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.49), Size = UDim2.new(0.9, 0, 0, 36), Text = "discord.gg/nsmw", Font = fnb, TextSize = 26, TextColor3 = white, TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1, ZIndex = 251 })
            local spSub = txt(sp, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.545), Size = UDim2.new(0.9, 0, 0, 22), Text = "loading ...", Font = fn, TextSize = 13, TextColor3 = rgb(195, 195, 206), TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 1, ZIndex = 251 })
            tween(spTitle, 0.18, { TextTransparency = 0 })
            tween(spSub, 0.18, { TextTransparency = 0 })
            task.wait(0.45)
            if rt._unloaded then pcall(function() sp:Destroy() end); return end
            tween(spTitle, 0.22, { TextTransparency = 1 })
            tween(spSub, 0.22, { TextTransparency = 1 })
            task.delay(0.25, function() pcall(function() sp:Destroy() end) end)
        end
        if not rt._unloaded then pcall(setOpen, true) end
    end)

    return rt
end

pcall(function() getgenv().NSMW_GUI = Library end)
return Library
