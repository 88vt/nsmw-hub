-- Standalone PC & Mobile GUI library for layout testing.
if not game:IsLoaded() then game.Loaded:Wait() end

pcall(function()
    local old = getgenv().nsmwTestUiRef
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
local rowH = 20

local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end

local colors = {
    win = rgb(10, 10, 10), side = rgb(8, 8, 8), box = rgb(14, 14, 14),
    boxLine = rgb(36, 36, 36), headLine = rgb(28, 28, 28), line = rgb(26, 26, 26),
    on = rgb(245, 245, 245), off = rgb(95, 95, 95), dim = rgb(135, 135, 135),
    sec = rgb(105, 105, 105), field = rgb(20, 20, 20), fieldLine = rgb(44, 44, 44),
    checkLine = rgb(70, 70, 70), trackLine = rgb(66, 66, 66), sel = rgb(22, 22, 22),
    swOff = rgb(38, 38, 38), text = rgb(248, 248, 248), faint = rgb(75, 75, 75),
}

local accents = {
    White = rgb(245, 245, 245), Red = rgb(240, 30, 30), Crimson = rgb(200, 16, 46),
    Rose = rgb(255, 70, 110), Orange = rgb(255, 122, 26), Amber = rgb(255, 170, 30),
    Gold = rgb(245, 190, 60), Lime = rgb(190, 240, 40), Green = rgb(70, 215, 120),
    Mint = rgb(60, 230, 170), Cyan = rgb(50, 205, 230), Sky = rgb(90, 180, 255),
    Blue = rgb(70, 140, 255), Purple = rgb(150, 95, 245), Magenta = rgb(230, 50, 200),
    Pink = rgb(240, 95, 190),
}
local accentOrder = {
    "White", "Red", "Crimson", "Rose", "Orange", "Amber", "Gold", "Lime",
    "Green", "Mint", "Cyan", "Sky", "Blue", "Purple", "Magenta", "Pink",
}

local bgs = {
    Black = rgb(10, 10, 10), Dark = rgb(18, 18, 18), Graphite = rgb(26, 26, 28),
    Navy = rgb(14, 16, 26), Wine = rgb(24, 12, 14), Forest = rgb(12, 20, 15), Purple = rgb(20, 14, 28),
}
local bgOrder = { "Black", "Dark", "Graphite", "Navy", "Wine", "Forest", "Purple" }
local animOrder = { "Smooth", "Fast", "Slow", "Off" }

local groupIcons = {
    { "spam", "bolt" }, { "protect", "shield" }, { "anti", "shield" }, { "key", "key" },
    { "bind", "key" }, { "parry", "combat" }, { "esp", "visual" }, { "visual", "visual" },
    { "camera", "visual" }, { "song", "songs" }, { "music", "songs" }, { "sound", "songs" },
    { "skin", "cosmetics" }, { "sword", "cosmetics" }, { "emote", "cosmetics" },
    { "avatar", "player" }, { "player", "player" }, { "move", "player" },
    { "world", "world" }, { "map", "world" }, { "sky", "world" },
    { "config", "config" }, { "setting", "config" }, { "theme", "config" }, { "ui", "config" },
}

local assets = {
    glow_v1 = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAMAAAD04JH5AAADAFBMVEX///8AAAD///////////////////////////8AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHGQKBAAABAHRSTlMMAC5Obo6uz+4AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAxHNqYgAAAqdJREFUeNrdm9tOxDAMRE1Lm/z/F4PECm0bX8ahyUSMeIVzZJfdtrHlgxzp/sVbZgqImQkCEmakgIAZISAw/eUgjwpIV54TEBlnIAP5kIGMo2MOMpgfGshgfKgg4/m+gYzH+woyhe8YyBy+bSCd/K1Jp4F04DczHQqS5W9BsgaS4m9QUgaS4G9wEga4wJbKHwSewNsKscBTfNRAEL725/dbYAVfAOPvRnoMJM3f3aQNQoEUHlOwBUL+DiVlIAn+Didh4At4/M9Lcga6gM/36JoDauAJWPxPM7CBJuAWAMLfFLASCFQAFH9VgEogKf4VdfzGUEAMpJN/NOk0sAQUvos3FBwDWKDlH2Y8A18gwT/cpA0kuALu/AvtfEVVaAz0q0CwAij88xLbIChBIGDxTyWhgS2ANsDDvyugTYAFrvzTiWqQFsD55SzfP90GOYGGX95iGIACVgc8fmmCGCg9kFwBbP7dAC2BI2Dzi5HYABFwChDwrwZICX4E/A60BXgn1u+0Bm0J7B5IogN3fv2NaoD1ABPQClAvMUvwVwGzALWGBloPYoHNF7D4NwP0IlCOYjSBoxGo1TTQe2BehdLVgVptg2QPkgIlFijPCzQdqDUsgdmDboEzJ3COESiIQBkocLr8l8H4CgQC5T8LLNIC+kXI+TdkfhDRP4o5X0bzvo7pNySr3ZKtdlNKvC2f92BCfzRb7eGU/3g+/wUF/RXNci+p6K/p5r+opL+qXe9l9fTX9fQDC/6RzXqHVtOP7egHl/yjW/7hNf34nj/AQB/h4A+x0Md4+INM/FEu+jAbf5yPP9DIH+nkD7Xyx3rpg8380W7+cDt/vH+BBQf+igd/yYW/5rPAohN/1WuBZTf+ut8KC4/8lU/+0usCa79rLD6vsPq9xPL7o/kCQYmCLYAhXWIAAAAASUVORK5CYII=",
    shadow_v1 = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAMAAAD04JH5AAADAFBMVEUAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACzMPSIAAABAHRSTlMHLk/wb47QrwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA4y2Q4gAAAb9JREFUeNrtmlGOwyAMRJs6gfvfuJ8tGBMD7g5bzTtA58lGFTF+PAghhBBCyDBHD2D0tzWOUcDxoQrHPOj8CAP1k88+wQpj4YZEVP5zhBiD6fhaYT2//vWzRUdhMf822tJYMmjlnz5iDHT+6UcbrOdXEVeNoTBtYMdfPWyFyQLU+dc9tcFUCdr5l5d1A0d+LnEYTAuo+GyhFGYFOvn5jhCDT4EiP3vQBqMCugAj+aXBVAlUAXR80miF6RK0G9BNrx3aTZgVKPJTH20wLlB3oGhASj6DdxPGe9ApQPKwXIKWgJUvIj2DEIF2AaTGLsGCgFkAadEtQYRAP75QWBIwO3Cb/zZY6oEl4MgvDQIFPgsg4jEoevB/BVpnUMRlsHIKDYE0JJDCBKozKDJQguIUrgjkSYFMgXgBEa8BBX5PIA0KJLaAAvwr/ikB6H0AfiOC3gl5Ld/ny+hvvw3hX8c7zQfgE5I9ZkSoKRlwTgiflO4yK4ZPy4HvBfAXE/ybEfzVbJt3Q9zLKfztGP96jt8fgG9Q4HdI4Fs0+D0i/CYVfpcMv02H3yfcYKNyg51S/FbtDnvFG2xWb7FbTgghhBDyDV67XGfat0ch0QAAAABJRU5ErkJggg==",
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

local function tween(obj, dur, props, style, dir)
    local tw = TweenService:Create(obj, TweenInfo.new(dur, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
    tw:Play()
    return tw
end

local function numSeq(pairsList)
    local keys = {}
    for i = 1, #pairsList, 2 do keys[#keys + 1] = NumberSequenceKeypoint.new(pairsList[i], pairsList[i + 1]) end
    return NumberSequence.new(keys)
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
    if not ok then warn("[nsmw ui] " .. tostring(err)) end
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
    if type(name) ~= "string" then return nil end
    local ok, code = pcall(function() return Enum.KeyCode[name] end)
    return ok and code or nil
end

local function contrastText(accent)
    return (0.299 * accent.R + 0.587 * accent.G + 0.114 * accent.B) > 0.62 and rgb(14, 14, 14) or white
end

local function parseArgs(flag, opts)
    if type(flag) == "table" then return flag.flag, flag end
    return flag, opts or {}
end

local function pressFx(btn)
    local sc = btn:FindFirstChildOfClass("UIScale") or new("UIScale", { Parent = btn })
    btn.MouseButton1Down:Connect(function() tween(sc, 0.08, { Scale = 0.93 }) end)
    btn.MouseButton1Up:Connect(function() tween(sc, 0.3, { Scale = 1 }, Enum.EasingStyle.Back) end)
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
    local b = new("TextButton", { Parent = parent, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(58, 16), BackgroundColor3 = ctx.acc, BackgroundTransparency = 1, AutoButtonColor = false, Text = tostring(text), Font = fnb, TextSize = 11, TextColor3 = ctx.acc, ZIndex = 6 }, { corner(3) })
    applyFont(b, Enum.FontWeight.Bold)
    ctx.onAcc(stroke(b, ctx.acc, 1), "Color")
    ctx.onAcc(b, "TextColor3", function() return b.BackgroundTransparency > 0.5 end)
    ctx.onAcc(b, "BackgroundColor3")
    b.MouseEnter:Connect(function() tween(b, 0.15, { BackgroundTransparency = 0, TextColor3 = contrastText(ctx.acc) }) end)
    b.MouseLeave:Connect(function() tween(b, 0.2, { BackgroundTransparency = 1, TextColor3 = ctx.acc }) end)
    pressFx(b)
    return b
end

local function makeKeyButton(ctx, parent, xRight)
    local kb = new("TextButton", { Parent = parent, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, xRight or 0, 0.5, 0), Size = UDim2.fromOffset(70, 18), BackgroundTransparency = 1, AutoButtonColor = false, Text = "None", Font = fn, TextSize = 12, TextColor3 = colors.off, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 6 })
    applyFont(kb)
    kb.MouseEnter:Connect(function() tween(kb, 0.15, { TextColor3 = ctx.acc }) end)
    return kb
end

local function attachToggle(ctx, g, flag, opts)
    flag, opts = parseArgs(flag, opts)
    local state = opts.default == true
    if flag and ctx.rt._flags[flag] ~= nil then state = ctx.rt._flags[flag] == true end
    local title = tostring(opts.title or flag or "Toggle")
    local wantKey = opts.keybind == true and not ctx.touchOnly
    local merged = not g.headUsed and g.rows == 0 and string.lower(title) == string.lower(g.title)
    local m = { _group = g, kind = "toggle", title = title, default = opts.default == true }
    local render, r, tl, cbParts, kb

    if merged then
        g.headUsed = true
        if wantKey then
            local kr = g._row()
            g._label(kr, title .. " Hotkey", 80, true)
            kb = makeKeyButton(ctx, kr)
            table.insert(ctx.searchRows, { r = kr, g = g, text = string.lower(title .. " hotkey") })
        end
        r = new("Frame", { Parent = g.box, LayoutOrder = g._nextOrder(), Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, ZIndex = 3 })
        local track = new("Frame", { Parent = g._head, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(34, 14), BackgroundColor3 = colors.swOff, ZIndex = 6 }, { corner("full") })
        local knob = new("Frame", { Parent = track, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(8, 8), BackgroundColor3 = white, ZIndex = 7 }, { corner("full") })
        ctx.onAcc(track, "BackgroundColor3", function() return state end)
        new("TextButton", { Parent = g._head, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 8 }).Activated:Connect(function() m:set_value(not state) end)
        render = function(anim)
            local bg = state and ctx.acc or colors.swOff
            local pos = state and UDim2.new(1, -11, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
            if anim then tween(track, 0.2, { BackgroundColor3 = bg }); tween(knob, 0.3, { Position = pos }, Enum.EasingStyle.Back)
            else track.BackgroundColor3 = bg; knob.Position = pos end
        end
        ctx.hint(g._head, opts.description)
    else
        r = g._row()
        tl = g._label(r, title, wantKey and 90 or 24, state)
        local cb = new("Frame", { Parent = r, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = ctx.acc, BackgroundTransparency = 1, ZIndex = 5 }, { corner(2) })
        local st = stroke(cb, colors.checkLine, 1)
        local mark = new("Frame", { Parent = cb, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 6, Visible = false })
        local tc = contrastText(ctx.acc)
        ctx.marks[#ctx.marks + 1] = new("Frame", { Parent = mark, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(4, 7), Size = UDim2.fromOffset(5, 1.8), Rotation = 45, BackgroundColor3 = tc, BorderSizePixel = 0, ZIndex = 7 })
        ctx.marks[#ctx.marks + 1] = new("Frame", { Parent = mark, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(7.5, 5.5), Size = UDim2.fromOffset(7, 1.8), Rotation = -50, BackgroundColor3 = tc, BorderSizePixel = 0, ZIndex = 7 })
        cbParts = { cb = cb, st = st, mark = mark, sc = new("UIScale", { Parent = cb }) }

        if wantKey then kb = makeKeyButton(ctx, r, -20) end
        new("TextButton", { Parent = r, Size = UDim2.new(1, wantKey and -84 or 0, 1, 0), BackgroundTransparency = 1, Text = "", ZIndex = 7 }).Activated:Connect(function() m:set_value(not state) end)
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
                tween(cbParts.sc, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
                tween(tl, 0.18, { TextColor3 = state and colors.on or colors.off })
            else
                tl.TextColor3 = state and colors.on or colors.off
            end
        end
    end

    m.frame = r
    render(false)
    function m:set_value(val, silent)
        state = val == true
        if flag then ctx.rt._flags[flag] = state; ctx.changed() end
        render(true)
        if not silent then safeCall(opts.callback, state) end
    end
    function m:get_value() return state end
    function m:set_visible(x) if merged then g.card.Visible = x else r.Visible = x end end
    function m:is_visible() return merged and g.card.Visible or r.Visible end

    if flag then ctx.rt._flags[flag] = state; ctx.rt._byFlag[flag] = m end
    if wantKey and kb then
        local bindText = "None"
        local bind = { key = nil, fn = function() if opts.key_action then safeCall(opts.key_action) else m:set_value(not state) end end }
        local savedKey = flag and keyFromName(ctx.rt._flags[flag .. "__key"]) or nil
        if savedKey then bind.key, bindText = savedKey, savedKey.Name end
        table.insert(ctx.binds, bind)
        local function paintBind() kb.Text = bindText; kb.TextColor3 = bind.key and colors.dim or colors.off end
        paintBind()
        kb.MouseLeave:Connect(paintBind)
        kb.Activated:Connect(function()
            bindText = "..."
            paintBind()
            ctx.capturing = function(code)
                if code == Enum.KeyCode.Escape or code == Enum.KeyCode.Backspace then bind.key, bindText = nil, "None"
                else bind.key, bindText = code, code.Name end
                if flag then ctx.rt._flags[flag .. "__key"] = bind.key and bind.key.Name or nil; ctx.changed() end
                paintBind()
            end
        end)
    end

    ctx.rt._allToggles[#ctx.rt._allToggles + 1] = m
    if not merged then g._register(r, title, opts.description) end
    if state and opts.callback then task.defer(safeCall, opts.callback, state) end
    return m
end

local function attachSlider(ctx, g, flag, opts)
    flag, opts = parseArgs(flag, opts)
    local mn, mx = tonumber(opts.minimum) or 0, tonumber(opts.maximum) or 100
    local def = math.clamp(tonumber(opts.default) or mn, mn, mx)
    local value = (flag and tonumber(ctx.rt._flags[flag])) and math.clamp(tonumber(ctx.rt._flags[flag]), mn, mx) or def
    local title = tostring(opts.title or flag or "Slider")
    local r = g._row()
    local tl = g._label(r, title, 146, true)

    local valBox = new("Frame", { Parent = r, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -112, 0.5, 0), Size = UDim2.fromOffset(44, 16), BackgroundColor3 = colors.field, BackgroundTransparency = 1, ZIndex = 4 }, { corner(3) })
    local valSt = stroke(valBox, colors.fieldLine, 1, 1)
    local valTxt = new("TextBox", { Parent = valBox, Position = UDim2.fromOffset(3, 0), Size = UDim2.new(1, -6, 1, 0), BackgroundTransparency = 1, Text = "", ClearTextOnFocus = false, Font = fnb, TextSize = 11, TextColor3 = ctx.acc:Lerp(colors.win, 0.45), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })
    applyFont(valTxt, Enum.FontWeight.Bold)
    ctx.valTexts[#ctx.valTexts + 1] = valTxt

    local track = new("Frame", { Parent = r, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(108, 7), BackgroundTransparency = 1, ZIndex = 4 }, { corner("full") })
    stroke(track, colors.trackLine, 1)
    local fill = new("Frame", { Parent = track, Size = UDim2.fromScale(0, 1), BackgroundColor3 = ctx.acc, BorderSizePixel = 0, ZIndex = 5 }, { corner("full") })
    ctx.onAcc(fill, "BackgroundColor3")
    local hitBar = new("TextButton", { Parent = r, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 4, 0, 0), Size = UDim2.fromOffset(116, rowH), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 7 })

    local function snap(x)
        local inc = tonumber(opts.increment)
        if inc and inc > 0 and inc < 1 then return math.floor(math.floor(x / inc + 0.5) * inc * 1000 + 0.5) / 1000 end
        return opts.rounding == true and math.floor(x + 0.5) or math.floor(x * 10 + 0.5) / 10
    end

    local function render(val, anim)
        local alpha = mx > mn and (val - mn) / (mx - mn) or 0
        if anim then tween(fill, 0.12, { Size = UDim2.fromScale(alpha, 1) }, Enum.EasingStyle.Quad) else fill.Size = UDim2.fromScale(alpha, 1) end
        valTxt.Text = tostring(val) .. (opts.suffix or "")
    end
    render(value, false)

    local m = { frame = r, kind = "slider", title = title, min = mn, max = mx, default = def }
    local function commit(val, silent, anim)
        val = math.clamp(snap(val), mn, mx)
        local changed = val ~= value
        value = val
        render(val, anim)
        if flag then ctx.rt._flags[flag] = val; if changed then ctx.changed() end end
        if not silent and changed then safeCall(opts.callback, val) end
    end
    function m:set_value(val, silent)
        local nv = math.clamp(snap(tonumber(val) or mn), mn, mx)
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

    local dragging, dragInput = false, nil
    local function setFromX(x)
        commit(mn + (mx - mn) * math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1), false, false)
    end
    hitBar.InputBegan:Connect(function(i)
        if not isPress(i) then return end
        dragging, dragInput = true, i
        tween(valTxt, 0.15, { TextColor3 = ctx.acc })
        tween(tl, 0.15, { TextColor3 = white })
        setFromX(i.Position.X)
    end)
    ctx.connect(UIS.InputChanged, function(i) if dragging and isMove(i) and sameDrag(dragInput, i) then setFromX(i.Position.X) end end)
    ctx.connect(UIS.InputEnded, function(i)
        if dragging and isPress(i) and sameDrag(dragInput, i) then
            dragging, dragInput = false, nil
            tween(valTxt, 0.3, { TextColor3 = ctx.acc:Lerp(colors.win, 0.45) })
            tween(tl, 0.3, { TextColor3 = colors.on })
        end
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
        tween(valSt, 0.2, { Color = colors.fieldLine, Transparency = 1 })
        valTxt.TextColor3 = ctx.acc:Lerp(colors.win, 0.45)
        if n then commit(n, false, true) end
        render(value, false)
    end)

    g._register(r, title, opts.description)
    return m
end

local function attachDropdown(ctx, g, flag, opts)
    flag, opts = parseArgs(flag, opts)
    local options = opts.options or {}
    local def = opts.default ~= nil and opts.default or options[1]
    local cur = (flag and ctx.rt._flags[flag] ~= nil and table.find(options, ctx.rt._flags[flag])) and ctx.rt._flags[flag] or def
    local title = tostring(opts.title or flag or "Dropdown")
    local r = g._row()
    r.ClipsDescendants = true
    g._label(r, title, 136, true)

    local field = new("TextButton", { Parent = r, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 3), Size = UDim2.fromOffset(126, 14), BackgroundColor3 = colors.field, AutoButtonColor = false, Text = "", ZIndex = 5 }, { corner(2) })
    local fst = stroke(field, colors.fieldLine, 1)
    local curTxt = txt(field, { Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -22, 1, 0), Text = "", Font = fn, TextSize = 10, TextColor3 = colors.dim, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6 })
    local arrow = new("Frame", { Parent = field, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -5, 0.5, 0), Size = UDim2.fromOffset(8, 8), BackgroundTransparency = 1, ZIndex = 6 })
    for k = -1, 1, 2 do
        new("Frame", { Parent = arrow, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, k * 1.6, 0.5, 0), Size = UDim2.fromOffset(5, 1.4), Rotation = k * -45, BackgroundColor3 = colors.dim, BorderSizePixel = 0, ZIndex = 7 })
    end

    local list = new("Frame", { Parent = r, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 20), Size = UDim2.fromOffset(126, 0), BackgroundColor3 = colors.field, ZIndex = 8, ClipsDescendants = true }, { corner(2) })
    stroke(list, colors.fieldLine, 1)
    new("UIListLayout", { Parent = list, SortOrder = Enum.SortOrder.LayoutOrder })

    local m = { frame = r, kind = "dropdown", title = title }
    local isOpen, items = false, {}

    local function paint()
        curTxt.Text = tostring(cur == nil and "-" or cur)
        for o, b in pairs(items) do b.TextColor3 = o == cur and ctx.acc or colors.dim end
    end

    local function build()
        for _, b in pairs(items) do b:Destroy() end
        items = {}
        for i, o in ipairs(options) do
            local b = new("TextButton", { Parent = list, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 17), BackgroundColor3 = white, BackgroundTransparency = 1, AutoButtonColor = false, Text = "  " .. tostring(o), Font = fn, TextSize = 10.5, TextColor3 = colors.dim, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 9 })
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
            b.Activated:Connect(function() m:set_value(o); ctx.closeDrops() end)
            items[o] = b
        end
        paint()
    end

    local function setOpenD(on)
        isOpen = on
        local h = math.min(#options, 8) * 17
        tween(r, 0.25, { Size = UDim2.new(1, 0, 0, on and (rowH + h + 4) or rowH) })
        tween(list, 0.25, { Size = UDim2.fromOffset(126, on and h or 0) })
        tween(arrow, 0.2, { Rotation = on and 180 or 0 })
        tween(fst, 0.2, { Color = on and ctx.acc or colors.fieldLine })
    end

    field.Activated:Connect(function()
        if isOpen then ctx.closeDrops() else ctx.closeDrops(); setOpenD(true); ctx.openDrop = setOpenD end
    end)
    build()

    function m:set_value(val, silent)
        cur = val
        paint()
        if flag then ctx.rt._flags[flag] = val; ctx.changed() end
        if not silent then safeCall(opts.callback, val) end
    end
    function m:get_value() return cur end
    function m:set_options(newOpts, sel)
        options = newOpts or {}
        if sel ~= nil then cur = sel elseif not table.find(options, cur) then cur = options[1] end
        build()
        if isOpen then setOpenD(false) end
    end
    function m:add_option(o, sel) table.insert(options, o); build(); if sel then self:set_value(o) end end
    function m:get_options() return options end
    function m:set_visible(x) r.Visible = x end
    function m:is_visible() return r.Visible end

    if flag then ctx.rt._flags[flag] = cur; ctx.rt._byFlag[flag] = m end
    if cur ~= def then task.defer(safeCall, opts.callback, cur) end
    g._register(r, title, opts.description)
    return m
end

local function attachButton(ctx, g, flag, opts)
    flag, opts = parseArgs(flag, opts)
    local title = tostring(opts.title or "Button")
    local r = g._row(rowH + 2)
    g._label(r, title, 70, true)
    local b = makePillButton(ctx, r, opts.button_text or "Run")
    b.Activated:Connect(function()
        local prevText = b.Text
        safeCall(opts.callback)
        b.Text = "Done"
        task.delay(0.8, function() if b.Parent then b.Text = prevText end end)
    end)
    g._register(r, title, opts.description)
    return { frame = r, kind = "button", title = title, set_visible = function(_, x) r.Visible = x end, is_visible = function() return r.Visible end }
end

local function attachTextbox(ctx, g, flag, opts)
    flag, opts = parseArgs(flag, opts)
    local title = tostring(opts.title or flag or "Text")
    local r = g._row(rowH + 2)
    g._label(r, title, 136, true)
    local field = new("Frame", { Parent = r, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(126, 17), BackgroundColor3 = colors.field, ZIndex = 5 }, { corner(2) })
    local fst = stroke(field, colors.fieldLine, 1)
    local tb = new("TextBox", { Parent = field, Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -12, 1, 0), BackgroundTransparency = 1, Text = (flag and type(ctx.rt._flags[flag]) == "string") and ctx.rt._flags[flag] or tostring(opts.default or ""), PlaceholderText = tostring(opts.placeholder or ""), PlaceholderColor3 = colors.faint, TextColor3 = colors.on, Font = fn, TextSize = 10.5, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, ZIndex = 6 })
    applyFont(tb)
    tb.Focused:Connect(function() tween(fst, 0.2, { Color = ctx.acc }) end)
    tb.FocusLost:Connect(function(enter)
        tween(fst, 0.25, { Color = colors.fieldLine })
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
    flag, opts = parseArgs(flag, opts)
    local title = tostring(opts.title or flag or "Info")
    local r = g._row(40)
    local tl = txt(r, { Size = UDim2.new(1, 0, 0, 18), Text = title, Font = fnb, TextSize = 12.5, TextColor3 = colors.on, ZIndex = 4 })
    local bodyTxt = txt(r, { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 18), Text = tostring(opts.text or ""), Font = fn, TextSize = 11.5, TextColor3 = colors.on, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 4 })
    local function fitHeight()
        local h = math.max(18, bodyTxt.TextBounds.Y + 2)
        bodyTxt.Size = UDim2.new(1, 0, 0, h)
        r.Size = UDim2.new(1, 0, 0, 22 + h)
    end
    bodyTxt:GetPropertyChangedSignal("TextBounds"):Connect(fitHeight)
    task.defer(fitHeight)
    local m = { frame = r, kind = "label", title = title }
    function m:set_text(t) bodyTxt.Text = tostring(t or ""); fitHeight() end
    function m:get_text() return bodyTxt.Text end
    function m:set_title(t) tl.Text = tostring(t or "") end
    function m:set_visible(x) r.Visible = x end
    function m:is_visible() return r.Visible end
    g._register(r, title, opts.text)
    return m
end

local function attachKeybind(ctx, g, flag, opts)
    flag, opts = parseArgs(flag, opts)
    local title = tostring(opts.title or "Keybind")
    local r = g._row()
    g._label(r, title, 80, true)
    local kb = makeKeyButton(ctx, r)
    local bind = { key = nil, fn = function() safeCall(opts.callback) end }
    local function paintKey() kb.Text = bind.key and bind.key.Name or "None"; kb.TextColor3 = bind.key and colors.dim or colors.off end
    if flag then bind.key = keyFromName(ctx.rt._flags[flag]) end
    paintKey()
    kb.MouseLeave:Connect(paintKey)
    table.insert(ctx.binds, bind)
    kb.Activated:Connect(function()
        kb.Text = "..."
        ctx.capturing = function(code)
            bind.key = (code == Enum.KeyCode.Escape or code == Enum.KeyCode.Backspace) and nil or code
            if flag then ctx.rt._flags[flag] = bind.key and bind.key.Name or nil; ctx.changed() end
            paintKey()
        end
    end)
    g._register(r, title, opts.description)
    return { frame = r, kind = "keybind", title = title, set_visible = function(_, x) r.Visible = x end, is_visible = function() return r.Visible end }
end

local Library = {}

function Library.new(opts)
    opts = type(opts) == "table" and opts or {}
    local brandTitle = tostring(opts.title or "NSMW")
    local brandShort = tostring(opts.short_title or string.upper(brandTitle:sub(1, 2)))
    local footerDefault = tostring(opts.footer or "NSMW Hub")
    local configPath = tostring(opts.config_path or "NSMW_UI/config.json")
    local toggleKey = opts.toggle_key or Enum.KeyCode.RightShift
    local touchOnly = (UIS.TouchEnabled and not UIS.KeyboardEnabled) or (opts.mobile == true)

    local rt = { _flags = {}, _byFlag = {}, _allToggles = {}, _autosave = true, _unloaded = false, _notifyOff = false, _animating = false }
    local conns = {}
    local function connect(signal, fnRef)
        local c = signal:Connect(fnRef)
        conns[#conns + 1] = c
        return c
    end

    do
        local saved
        pcall(function() if isfile and readfile and isfile(configPath) then saved = HttpService:JSONDecode(readfile(configPath)) end end)
        if type(saved) == "table" then
            if saved.__autosave == false then
                rt._autosave = false
            else
                for k, val in pairs(saved) do
                    if type(k) == "string" and k:sub(1, 2) ~= "__" then rt._flags[k] = val end
                end
            end
        end
    end

    local function writeConfig(data)
        if not writefile then return false end
        return (pcall(function()
            if makefolder and isfolder and not isfolder("NSMW_UI") then makefolder("NSMW_UI") end
            writefile(configPath, HttpService:JSONEncode(data))
        end))
    end

    local saveQueued = false
    function rt:_save(force)
        if not (force or rt._autosave) then return false end
        local data = { __autosave = rt._autosave }
        for k, val in pairs(rt._flags) do
            local t = type(val)
            if t == "boolean" or t == "number" or t == "string" then data[k] = val end
        end
        return writeConfig(data)
    end
    local function markChanged()
        if not rt._autosave or saveQueued then return end
        saveQueued = true
        task.delay(0.6, function() saveQueued = false; if not rt._unloaded then rt:_save() end end)
    end
    function rt:set_autosave(on) rt._autosave = on == true; if rt._autosave then rt:_save(true) else writeConfig({ __autosave = false }) end end
    function rt:get_autosave() return rt._autosave end
    function rt:save_now() return rt:_save(true) end
    function rt:reset_config() return writeConfig({ __autosave = rt._autosave }) end
    function rt:load() return self._flags end
    function rt:set_notifications(on) rt._notifyOff = on == false end

    local ctx = { rt = rt, acc = accents.White, touchOnly = touchOnly, connect = connect, changed = markChanged, binds = {}, capturing = nil, searchRows = {}, valTexts = {}, marks = {}, openDrop = nil }
    local accRefs = {}
    function ctx.onAcc(obj, prop, when)
        accRefs[#accRefs + 1] = { o = obj, p = prop, w = when }
        if not when or when() then pcall(function() obj[prop] = ctx.acc end) end
    end
    function ctx.closeDrops()
        if ctx.openDrop then pcall(ctx.openDrop, false); ctx.openDrop = nil end
    end
    function rt:close_all_dropdowns() ctx.closeDrops() end

    local rw, rh, sideW, headH, footH = 826, 523, 262, 62, 23
    local minW, minH, maxW, maxH = 760, 460, 1300, 860
    do
        local w, h = tonumber(rt._flags.NSMW_UI_W), tonumber(rt._flags.NSMW_UI_H)
        if w and h then rw, rh = math.clamp(math.floor(w), minW, maxW), math.clamp(math.floor(h), minH, maxH) end
    end

    local gui = new("ScreenGui", { Name = "NSMW_TestUI_Panel", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 100 })
    pcall(function() gui.ScreenInsets = Enum.ScreenInsets.None end)
    gui.Parent = guiParent()

    local root = new("Frame", { Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(rw, rh), BackgroundTransparency = 1, Visible = false })
    local fit = new("UIScale", { Parent = root })
    local uiMul = 1
    local function refit()
        local v = gui.AbsoluteSize
        local sc = touchOnly
            and math.max(0.35, math.min(0.9, (v.X - 24) / rw * 0.9, (v.Y - 24) / rh * 0.86))
            or math.max(0.45, math.min(1.1, (v.X - 40) / rw, (v.Y - 40) / rh, v.Y / 1050))
        fit.Scale = sc * uiMul
    end
    gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
    refit()
    function rt:set_ui_scale(pct) uiMul = math.clamp((tonumber(pct) or 100) / 100, 0.6, 1.5); refit() end

    local body = new("Frame", { Name = "Body", Parent = root, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
    local pop = new("UIScale", { Parent = body })
    local shadowA = loadAsset("shadow_v1")
    if shadowA then
        new("ImageLabel", { Parent = body, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 10), Size = UDim2.new(1, 90, 1, 90), BackgroundTransparency = 1, Image = shadowA, ImageColor3 = black, ImageTransparency = 0.05, ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(48, 48, 80, 80), SliceScale = 1, ZIndex = 0 })
    else
        new("Frame", { Parent = body, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.new(1, 10, 1, 10), BackgroundColor3 = black, BackgroundTransparency = 0.7, BorderSizePixel = 0, ZIndex = 0 }, { corner(8) })
    end

    local glowA = loadAsset("glow_v1")
    local glows, glowOn, animMul = {}, true, 1
    local function addGlow(parent, props)
        local gl = new("ImageLabel", { Parent = parent, BackgroundTransparency = 1, Image = glowA or "", ImageColor3 = ctx.acc, ZIndex = 1 })
        for k, v in pairs(props) do gl[k] = v end
        glows[#glows + 1] = gl
        ctx.onAcc(gl, "ImageColor3")
        return gl
    end

    local win = new("Frame", { Parent = body, Size = UDim2.fromScale(1, 1), BackgroundColor3 = colors.win, ClipsDescendants = true, ZIndex = 1 }, { corner(4) })
    local winStroke = stroke(win, rgb(38, 38, 38), 1)
    if glowA then
        local logoLight = addGlow(win, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(131, 56), Size = UDim2.fromOffset(420, 240), ImageTransparency = 0.62 })
        addGlow(win, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -20, 1, -10), Size = UDim2.fromOffset(520, 420), ImageTransparency = 0.8 })
        addGlow(win, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 60, 1, 0), Size = UDim2.fromOffset(420, 260), ImageTransparency = 0.82 })
        task.spawn(function()
            local up = false
            while not rt._unloaded and win.Parent do
                if root.Visible then
                    up = not up
                    tween(logoLight, 2.2, { ImageTransparency = up and 0.5 or 0.68, Size = up and UDim2.fromOffset(450, 260) or UDim2.fromOffset(420, 240) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
                end
                task.wait(2.2)
            end
        end)
    else
        local g1 = new("Frame", { Parent = win, Size = UDim2.fromOffset(320, 150), BackgroundColor3 = ctx.acc, BorderSizePixel = 0, ZIndex = 1 })
        new("UIGradient", { Parent = g1, Rotation = 35, Transparency = numSeq({ 0, 0.78, 0.5, 0.95, 1, 1 }) })
        ctx.onAcc(g1, "BackgroundColor3")
        local g2 = new("Frame", { Parent = win, AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(280, 230), BackgroundColor3 = ctx.acc, BorderSizePixel = 0, ZIndex = 1 })
        new("UIGradient", { Parent = g2, Rotation = -140, Transparency = numSeq({ 0, 0.84, 0.5, 0.97, 1, 1 }) })
        ctx.onAcc(g2, "BackgroundColor3")
    end

    local bgImg = new("ImageLabel", { Parent = win, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, ImageTransparency = 1, ZIndex = 1 }, { corner(4) })
    local panelImage = false
    function rt:background_names() return table.clone(bgOrder) end
    function rt:set_background(name) win.BackgroundColor3 = bgs[name] or bgs.Black end
    function rt:set_bg_image(asset) bgImg.Image = asset or ""; bgImg.ImageTransparency = (panelImage and asset) and 0.9 or 1 end
    function rt:set_panel_image(on) panelImage = on == true; bgImg.ImageTransparency = (panelImage and bgImg.Image ~= "") and 0.9 or 1 end
    function rt:set_glow(on) glowOn = on ~= false; for _, gl in ipairs(glows) do if gl.Parent then gl.Visible = glowOn end end end
    function rt:set_panel_alpha(pct) win.BackgroundTransparency = math.clamp((tonumber(pct) or 0) / 100, 0, 0.6) end
    function rt:set_anim_speed(mode) animMul = (mode == "Fast" and 0.6) or (mode == "Slow" and 1.4) or (mode == "Off" and 0) or 1 end
    function rt:anim_names() return table.clone(animOrder) end

    local side = new("Frame", { Parent = win, Size = UDim2.new(0, sideW, 1, 0), BackgroundColor3 = colors.side, BackgroundTransparency = 0.5, BorderSizePixel = 0, ZIndex = 2 })
    new("Frame", { Parent = win, Position = UDim2.fromOffset(sideW, 0), Size = UDim2.new(0, 1, 1, -footH), BackgroundColor3 = colors.line, BorderSizePixel = 0, ZIndex = 3 })

    local shines = {}
    local paintLogo, brandIntro = function() end, function() end
    local logoA = opts.logo_asset
    local navY = logoA and 84 or 70

    if logoA then
        local hdr = new("Frame", { Parent = side, Size = UDim2.new(1, 0, 0, 80), BackgroundTransparency = 1, ZIndex = 3 })
        local lg = new("ImageLabel", { Parent = hdr, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 42), Size = UDim2.fromOffset(204, 62), BackgroundTransparency = 1, Image = logoA, ScaleType = Enum.ScaleType.Fit, ZIndex = 5 })
        local lgSc = new("UIScale", { Parent = lg })
        local sheen = new("ImageLabel", { Parent = lg, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = logoA, ImageColor3 = ctx.acc, ScaleType = Enum.ScaleType.Fit, ZIndex = 6 })
        ctx.onAcc(sheen, "ImageColor3")
        shines[#shines + 1] = new("UIGradient", { Parent = sheen, Rotation = 25, Offset = Vector2.new(-1, 0), Transparency = numSeq({ 0, 1, 0.38, 1, 0.5, 0.1, 0.62, 1, 1, 1 }) })
        brandIntro = function()
            lg.ImageTransparency, lgSc.Scale = 1, 1.2
            task.delay(0.1, function() tween(lg, 0.35, { ImageTransparency = 0 }, Enum.EasingStyle.Quad); tween(lgSc, 0.45, { Scale = 1 }, Enum.EasingStyle.Back) end)
        end
    else
        local logoGlow = txt(side, { Position = UDim2.fromOffset(22, 12), Size = UDim2.fromOffset(218, 44), Text = brandTitle, Font = fnk, TextSize = 24, TextColor3 = ctx.acc, TextTransparency = 0.72, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3, Weight = Enum.FontWeight.Heavy })
        ctx.onAcc(logoGlow, "TextColor3")
        ctx.onAcc(new("UIStroke", { Parent = logoGlow, Color = ctx.acc, Thickness = 4, Transparency = 0.88 }), "Color")
        local logo = txt(side, { Position = UDim2.fromOffset(22, 12), Size = UDim2.fromOffset(218, 44), Text = brandTitle, Font = fnk, TextSize = 24, TextColor3 = white, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4, Weight = Enum.FontWeight.Heavy })
        local logoGrad = new("UIGradient", { Parent = logo, Rotation = 90 })
        paintLogo = function()
            logoGrad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, white), ColorSequenceKeypoint.new(0.55, ctx.acc:Lerp(rgb(175, 175, 175), 0.45)), ColorSequenceKeypoint.new(1, ctx.acc) })
        end
        paintLogo()
        local logoShine = txt(side, { Position = UDim2.fromOffset(22, 12), Size = UDim2.fromOffset(218, 44), Text = brandTitle, Font = fnk, TextSize = 24, TextColor3 = white, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5, Weight = Enum.FontWeight.Heavy })
        shines[#shines + 1] = new("UIGradient", { Parent = logoShine, Rotation = 20, Offset = Vector2.new(-1, 0), Transparency = numSeq({ 0, 1, 0.42, 1, 0.5, 0.25, 0.58, 1, 1, 1 }) })
    end

    task.spawn(function()
        while not rt._unloaded and gui.Parent do
            for i = #shines, 1, -1 do
                local g = shines[i]
                if not g.Parent then table.remove(shines, i)
                else g.Offset = Vector2.new(-1, 0); tween(g, 1.6, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut) end
            end
            task.wait(3.2)
        end
    end)

    local navHold = new("Frame", { Parent = side, Position = UDim2.fromOffset(0, navY), Size = UDim2.new(1, 0, 1, -navY), BackgroundTransparency = 1, ZIndex = 3 })
    local ind = new("Frame", { Parent = navHold, Position = UDim2.fromOffset(22, 0), Size = UDim2.fromOffset(200, 36), BackgroundColor3 = colors.sel, BorderSizePixel = 0, ZIndex = 3, Visible = false }, { corner(4) })
    local indBar = new("Frame", { Parent = ind, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0), Size = UDim2.fromOffset(3, 24), BackgroundColor3 = ctx.acc, BorderSizePixel = 0, ZIndex = 4 }, { corner(1) })
    ctx.onAcc(indBar, "BackgroundColor3")
    if glowA then addGlow(ind, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -40, 0.5, 0), Size = UDim2.fromOffset(110, 70), ImageTransparency = 0.82, ZIndex = 3 }) end
    ctx.onAcc(txt(ind, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -16, 0.5, 0), Size = UDim2.fromOffset(10, 14), Text = "+", Font = fnk, TextSize = 13, TextColor3 = ctx.acc, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 }), "TextColor3")

    local head = new("Frame", { Parent = win, Position = UDim2.fromOffset(sideW + 1, 0), Size = UDim2.new(1, -sideW - 1, 0, headH), BackgroundTransparency = 1, ZIndex = 3 })
    new("Frame", { Parent = win, Position = UDim2.fromOffset(sideW + 1, headH), Size = UDim2.new(1, -sideW - 1, 0, 1), BackgroundColor3 = rgb(32, 32, 32), BorderSizePixel = 0, ZIndex = 3 })
    local pageTitle = txt(head, { Position = UDim2.fromOffset(49, 0), Size = UDim2.new(0, 200, 1, 0), Text = "", Font = fnb, TextSize = 15, TextColor3 = rgb(138, 138, 138), ZIndex = 4 })

    local searchBox = new("Frame", { Parent = head, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -66, 0.5, 0), Size = UDim2.fromOffset(170, 24), BackgroundColor3 = colors.field, ZIndex = 4 }, { corner(3) })
    local searchSt = stroke(searchBox, colors.fieldLine, 1)
    local search = new("TextBox", { Parent = searchBox, Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -18, 1, 0), BackgroundTransparency = 1, Text = "", PlaceholderText = "Search...", PlaceholderColor3 = colors.faint, TextColor3 = colors.on, Font = fn, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, ZIndex = 5 })
    applyFont(search)
    search.Focused:Connect(function() tween(searchSt, 0.2, { Color = ctx.acc }) end)
    search.FocusLost:Connect(function() tween(searchSt, 0.25, { Color = colors.fieldLine }) end)

    local function makeWinBtn(xOffset, glyph)
        local b = new("TextButton", { Parent = head, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, xOffset, 0.5, 0), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, AutoButtonColor = false, Text = glyph, Font = fnb, TextSize = 15, TextColor3 = colors.dim, ZIndex = 5 })
        applyFont(b, Enum.FontWeight.SemiBold)
        b.MouseEnter:Connect(function() tween(b, 0.15, { TextColor3 = ctx.acc }) end)
        b.MouseLeave:Connect(function() tween(b, 0.2, { TextColor3 = colors.dim }) end)
        return b
    end
    local closeBtn, minBtn = makeWinBtn(-14, "x"), makeWinBtn(-38, "-")

    local foot = new("Frame", { Parent = win, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, footH), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3 })
    local footTxt = txt(foot, { Size = UDim2.fromScale(1, 1), Text = footerDefault, Font = fn, TextSize = 12, TextColor3 = rgb(94, 94, 94), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4 })
    function ctx.hint(rowObj, desc)
        if not desc or tostring(desc) == "" then return end
        rowObj.MouseEnter:Connect(function() footTxt.Text, footTxt.TextColor3 = tostring(desc), rgb(150, 150, 150) end)
        rowObj.MouseLeave:Connect(function() footTxt.Text, footTxt.TextColor3 = footerDefault, rgb(94, 94, 94) end)
    end

    local miniLogo = opts.icon_asset or opts.logo_asset
    local toastHold = new("Frame", { Parent = gui, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(270, 400), BackgroundTransparency = 1, ZIndex = 300 })
    new("UIListLayout", { Parent = toastHold, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Right })
    new("UIScale", { Parent = toastHold, Scale = touchOnly and 0.8 or 1 })

    local toastN = 0
    function rt:notify(msg)
        if type(msg) ~= "table" or msg.allow == false or rt._notifyOff then return end
        toastN += 1
        local slot = new("Frame", { Parent = toastHold, LayoutOrder = toastN, Size = UDim2.fromOffset(270, 58), BackgroundTransparency = 1, ZIndex = 300 })
        local t = new("Frame", { Parent = slot, Position = UDim2.fromOffset(290, 0), Size = UDim2.fromScale(1, 1), BackgroundColor3 = colors.box, ZIndex = 300 }, { corner(4) })
        stroke(t, colors.boxLine, 1)
        new("Frame", { Parent = t, Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = ctx.acc, BorderSizePixel = 0, ZIndex = 301 })
        if miniLogo then
            new("ImageLabel", { Parent = t, Position = UDim2.fromOffset(12, 11), Size = UDim2.fromOffset(46, 36), BackgroundTransparency = 1, Image = miniLogo, ScaleType = Enum.ScaleType.Fit, ZIndex = 301 })
        else
            local badge = new("Frame", { Parent = t, Position = UDim2.fromOffset(14, 13), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = colors.field, ZIndex = 301 }, { corner(6) })
            stroke(badge, colors.fieldLine, 1)
            txt(badge, { Size = UDim2.fromScale(1, 1), Text = brandShort, Font = fnk, TextSize = 13, TextColor3 = ctx.acc, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 302 })
        end
        local tx = miniLogo and 66 or 56
        txt(t, { Position = UDim2.fromOffset(tx, 10), Size = UDim2.new(1, -(tx + 10), 0, 17), Text = tostring(msg.title or msg.Title or brandTitle), Font = fnb, TextSize = 13, TextColor3 = colors.text, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 301 })
        txt(t, { Position = UDim2.fromOffset(tx, 28), Size = UDim2.new(1, -(tx + 10), 0, 22), Text = tostring(msg.text or msg.content or msg.Content or msg.description or ""), Font = fn, TextSize = 11.5, TextColor3 = colors.dim, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 301 })
        local prog = new("Frame", { Parent = t, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = ctx.acc, BorderSizePixel = 0, ZIndex = 302 })
        local d = tonumber(msg.duration or msg.Duration) or 2.5
        tween(t, 0.45, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Back)
        tween(prog, d, { Size = UDim2.new(0, 0, 0, 2) }, Enum.EasingStyle.Linear)
        task.delay(d, function()
            if not slot.Parent then return end
            tween(t, 0.3, { Position = UDim2.fromOffset(290, 0) }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
            task.wait(0.31)
            if not slot.Parent then return end
            tween(slot, 0.18, { Size = UDim2.fromOffset(270, 0) })
            task.wait(0.2)
            slot:Destroy()
        end)
    end

    connect(UIS.InputBegan, function(input, gp)
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if ctx.capturing then local fnRef = ctx.capturing; ctx.capturing = nil; fnRef(input.KeyCode); return end
        if gp then return end
        for _, b in ipairs(ctx.binds) do if b.key and input.KeyCode == b.key then safeCall(b.fn) end end
    end)

    local customSections = type(opts.sections) == "table" and opts.sections or {}
    local sectionOrder, sectionIndex, secLabels = {}, {}, {}
    local pages, tabs, tabList, currentTab = {}, {}, {}, nil
    local rbPending = false

    local function cardHeight(g)
        local h = g.card.AbsoluteSize.Y
        if h > 0 then return h end
        local n = 0
        for _, c in ipairs(g.box:GetChildren()) do if c:IsA("GuiObject") and c.Visible then n += 1 end end
        return 34 + n * rowH
    end

    local function rebalancePage(p)
        local heights, k = { 0, 0 }, 0
        for _, g in ipairs(p.groups) do
            if not g.removed and g.card.Parent then
                k += 1
                local col = heights[1] <= heights[2] and 1 or 2
                if g.card.Parent ~= p.cols[col] then g.card.Parent = p.cols[col] end
                g.card.LayoutOrder = k
                if g.card.Visible then heights[col] += cardHeight(g) + 10 end
            end
        end
    end

    local function queueRebalance()
        if rbPending then return end
        rbPending = true
        task.delay(0.5, function()
            rbPending = false
            if rt._unloaded then return end
            if rt._animating then queueRebalance(); return end
            for _, pg in pairs(pages) do pcall(rebalancePage, pg) end
        end)
    end
    function rt:rebalance() for _, pg in pairs(pages) do pcall(rebalancePage, pg) end end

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
        for _, t in ipairs(tabList) do t.si, t.pos, t.sLabel = secOf(t.name, t.section); list[#list + 1] = t end
        table.sort(list, function(a, b)
            if a.si ~= b.si then return a.si < b.si end
            if a.pos ~= b.pos then return a.pos < b.pos end
            return a.idx < b.idx
        end)
        local y, lastSi = 4, nil
        for _, t in ipairs(list) do
            if t.si ~= lastSi then
                if lastSi then y += 6 end
                local lbl = secLabels[t.si]
                if not lbl then
                    lbl = txt(navHold, { Size = UDim2.fromOffset(200, 18), Text = t.sLabel or "Main", Font = fnb, TextSize = 14, TextColor3 = colors.sec, ZIndex = 4 })
                    secLabels[t.si] = lbl
                end
                lbl.Position = UDim2.fromOffset(22, y)
                y += 26
                lastSi = t.si
            end
            t.btn.Position, t.y = UDim2.fromOffset(22, y - 7), y - 7
            y += 40
        end
    end

    local function selectTab(name, instant)
        if currentTab == name and not instant then return end
        ctx.closeDrops()
        local old = currentTab and pages[currentTab]
        currentTab = name
        for _, t in ipairs(tabList) do
            local on = t.name == name
            local dur = instant and 0 or 0.22
            local ic = on and ctx.acc or rgb(90, 90, 90)
            if dur > 0 then
                tween(t.label, dur, { TextColor3 = on and colors.on or rgb(122, 122, 122) })
                if t.icon then tween(t.icon, dur, { [t.iconProp] = ic }) end
                tween(t.hold, 0.25, { Position = UDim2.new(0, 30, 0.5, 0) })
            else
                t.label.TextColor3 = on and colors.on or rgb(122, 122, 122)
                if t.icon then t.icon[t.iconProp] = ic end
            end
        end
        local t = tabs[name]
        if t then
            ind.Visible = true
            if instant then ind.Position = UDim2.fromOffset(22, t.y)
            else
                tween(ind, 0.32, { Position = UDim2.fromOffset(22, t.y) }, Enum.EasingStyle.Quint)
                indBar.Size = UDim2.fromOffset(3, 8)
                tween(indBar, 0.35, { Size = UDim2.fromOffset(3, 24) }, Enum.EasingStyle.Back)
            end
        end
        pageTitle.Text = name
        if not instant then
            pageTitle.Position, pageTitle.TextTransparency = UDim2.fromOffset(60, 0), 1
            tween(pageTitle, 0.3, { Position = UDim2.fromOffset(49, 0), TextTransparency = 0 })
        end
        local p = pages[name]
        if old and old ~= p then old.group.Visible = false end
        if p then
            p.group.Visible = true
            if not instant then
                p.group.Position = UDim2.fromOffset(sideW + 24, headH + 1)
                tween(p.group, 0.4, { Position = UDim2.fromOffset(sideW + 1, headH + 1) }, Enum.EasingStyle.Quint)
                local k = 0
                for _, g in ipairs(p.groups) do
                    if not g.removed and g.sc then
                        k += 1
                        g.sc.Scale = 0.9
                        task.delay(0.045 * k * animMul, function()
                            if g.sc.Parent then tween(g.sc, math.max(0.42 * animMul, 0.01), { Scale = 1 }, Enum.EasingStyle.Back) end
                        end)
                    end
                end
            end
        end
    end

    search:GetPropertyChangedSignal("Text"):Connect(function()
        local q = string.lower(search.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        for _, e in ipairs(ctx.searchRows) do
            if e.r.Parent then
                if q == "" then if e.hidden then e.r.Visible, e.hidden = e.saved, false end
                else
                    if not e.hidden then e.saved, e.hidden = e.r.Visible, true end
                    e.r.Visible = e.saved and string.find(e.text, q, 1, true) ~= nil
                end
            end
        end
        for _, p in pairs(pages) do
            for _, g in ipairs(p.groups) do
                if not g.removed then
                    local any = q == ""
                    if not any then for _, e in ipairs(ctx.searchRows) do if e.g == g and e.r.Visible then any = true; break end end end
                    g.card.Visible = any
                end
            end
        end
        if q ~= "" then
            for _, t in ipairs(tabList) do
                for _, g in ipairs(pages[t.name].groups) do
                    if g.card.Visible and not g.removed then if currentTab ~= t.name then selectTab(t.name) end; return end
                end
            end
        end
    end)

    local function makeGroup(p, gTitle, side0)
        local col = side0 == "right" and 2 or side0 == "left" and 1 or p.nextSide
        if side0 ~= "left" and side0 ~= "right" then p.nextSide = (p.nextSide % 2) + 1 end
        p.count += 1

        local card = new("Frame", { Parent = p.cols[col], LayoutOrder = p.count, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = colors.box, ZIndex = 3 }, { corner(4) })
        stroke(card, colors.boxLine, 1)
        local sc = new("UIScale", { Parent = card })
        new("UIListLayout", { Parent = card, SortOrder = Enum.SortOrder.LayoutOrder })

        local hd = new("Frame", { Parent = card, LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 33), BackgroundTransparency = 1, ZIndex = 4 })
        new("Frame", { Parent = hd, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = colors.headLine, BorderSizePixel = 0, ZIndex = 4 })
        local ihold = new("Frame", { Parent = hd, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, ZIndex = 5 })

        local gid, low = p.iconId, string.lower(gTitle)
        for _, mp in ipairs(groupIcons) do if low:find(mp[1], 1, true) then gid = "file:" .. mp[2]; break end end
        local gi, gp = makeIcon(ihold, gid, gTitle, 12)
        gi[gp] = ctx.acc
        ctx.onAcc(gi, gp)
        local htl = txt(hd, { Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -90, 1, 0), Text = gTitle, Font = fnb, TextSize = 14, TextColor3 = white, ZIndex = 5 })
        new("UIStroke", { Parent = htl, Color = white, Thickness = 1, Transparency = 0.88 })

        local inner = new("Frame", { Parent = card, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 3 })
        new("UIPadding", { Parent = inner, PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 9), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) })
        new("UIListLayout", { Parent = inner, SortOrder = Enum.SortOrder.LayoutOrder })

        local order = 0
        local g = { box = inner, card = card, sc = sc, title = gTitle, rows = 0, removed = false, headUsed = false, _head = hd }
        function g._nextOrder() order += 10; return order end
        function g._row(h)
            local r = new("Frame", { Parent = inner, LayoutOrder = g._nextOrder(), Size = UDim2.new(1, 0, 0, h or rowH), BackgroundTransparency = 1, Active = true, ZIndex = 3 })
            g.rows += 1
            return r
        end
        function g._label(r, title, rightW, on)
            return txt(r, { Size = UDim2.new(1, -(rightW or 30), 0, rowH), Text = title, Font = fn, TextSize = 13, TextColor3 = on and colors.on or colors.off, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4 })
        end
        function g._register(r, title, desc)
            table.insert(ctx.searchRows, { r = r, g = g, text = string.lower(tostring(title or "") .. " " .. tostring(desc or "")) })
            ctx.hint(r, desc)
        end

        function g:create_toggle(flag, v) return attachToggle(ctx, g, flag, v) end
        function g:create_slider(flag, v) return attachSlider(ctx, g, flag, v) end
        function g:create_dropdown(flag, v) return attachDropdown(ctx, g, flag, v) end
        function g:create_button(flag, v) return attachButton(ctx, g, flag, v) end
        function g:create_textbox(flag, v) return attachTextbox(ctx, g, flag, v) end
        function g:create_label(flag, v) return attachLabel(ctx, g, flag, v) end
        function g:create_keybind(flag, v) return attachKeybind(ctx, g, flag, v) end
        function g:remove() g.removed = true; card.Visible = false; card.Parent = nil end

        card:GetPropertyChangedSignal("AbsoluteSize"):Connect(queueRebalance)
        card:GetPropertyChangedSignal("Visible"):Connect(queueRebalance)
        queueRebalance()
        table.insert(p.groups, g)
        return g
    end

    function rt:create_tab(title, iconId, sectionName)
        local name = tostring(title)
        local p = pages[name]
        if not p then
            local idx = #tabList + 1
            local pg = new("Frame", { Parent = win, Position = UDim2.fromOffset(sideW + 1, headH + 1), Size = UDim2.new(1, -sideW - 1, 1, -headH - 1 - footH), BackgroundTransparency = 1, Visible = false, ZIndex = 2 })
            local scroll = new("ScrollingFrame", { Parent = pg, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2, ScrollBarImageColor3 = ctx.acc, ScrollBarImageTransparency = 0.3, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 2 })
            ctx.onAcc(scroll, "ScrollBarImageColor3")
            local wrap = new("Frame", { Parent = scroll, Position = UDim2.fromOffset(11, 11), Size = UDim2.new(1, -23, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 2 })
            new("UIPadding", { Parent = wrap, PaddingBottom = UDim.new(0, 12) })
            local cols = {}
            for c = 1, 2 do
                cols[c] = new("Frame", { Parent = wrap, Position = UDim2.new((c - 1) * 0.5, c == 2 and 6 or 0, 0, 0), Size = UDim2.new(0.5, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 2 })
                new("UIListLayout", { Parent = cols[c], Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder })
            end
            p = { group = pg, cols = cols, groups = {}, name = name, nextSide = 1, count = 0, iconId = iconId }
            pages[name] = p

            local btn = new("TextButton", { Parent = navHold, Size = UDim2.fromOffset(200, 36), BackgroundTransparency = 1, AutoButtonColor = false, Text = "", ZIndex = 5 })
            local hold = new("Frame", { Parent = btn, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 30, 0.5, 0), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, ZIndex = 6 })
            local icon, iconProp = makeIcon(hold, iconId, name)
            local label = txt(btn, { Position = UDim2.fromOffset(62, 0), Size = UDim2.new(1, -66, 1, 0), Text = name, Font = fn, TextSize = 14, TextColor3 = rgb(122, 122, 122), ZIndex = 6 })
            local t = { idx = idx, name = name, section = sectionName, btn = btn, label = label, icon = icon, iconProp = iconProp, hold = hold }
            tabs[name] = t
            table.insert(tabList, t)
            relayoutNav()

            btn.MouseEnter:Connect(function() if currentTab ~= name then tween(label, 0.15, { TextColor3 = colors.on }); tween(hold, 0.2, { Position = UDim2.new(0, 33, 0.5, 0) }) end end)
            btn.MouseLeave:Connect(function() if currentTab ~= name then tween(label, 0.2, { TextColor3 = rgb(122, 122, 122) }); tween(hold, 0.2, { Position = UDim2.new(0, 30, 0.5, 0) }) end end)
            btn.Activated:Connect(function() selectTab(name) end)
            if idx == 1 then task.defer(function() selectTab(name, true) end) end
        end

        local tab = {}
        function tab:create_group(gTitle, side0)
            if type(gTitle) == "table" then side0, gTitle = gTitle.side or side0, gTitle.title end
            return makeGroup(p, tostring(gTitle or "Group"), side0)
        end
        function tab:set_enabled(v) if tabs[name] then tabs[name].btn.Visible = v ~= false end end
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
            elseif not a.w or a.w() then pcall(function() a.o[a.p] = c end) end
        end
        paintLogo()
        local tc = contrastText(c)
        for i = #ctx.marks, 1, -1 do if ctx.marks[i].Parent then ctx.marks[i].BackgroundColor3 = tc else table.remove(ctx.marks, i) end end
        for _, t in ipairs(tabList) do if t.icon and t.name == currentTab then pcall(function() t.icon[t.iconProp] = c end) end end
        for i = #ctx.valTexts, 1, -1 do
            local vt = ctx.valTexts[i]
            if not vt.Parent then table.remove(ctx.valTexts, i)
            elseif not vt:IsFocused() then vt.TextColor3 = c:Lerp(colors.win, 0.45) end
        end
    end

    local pillGui = new("Frame", { Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -44, 0.5, 0), Size = UDim2.fromOffset(52, 52), BackgroundColor3 = rgb(14, 12, 14), BackgroundTransparency = 0.08, Visible = false, ZIndex = 200 }, { corner(16) })
    local pillSc = new("UIScale", { Parent = pillGui, Scale = 0 })
    local pillBase = touchOnly and 1.05 or 1
    do
        new("UIGradient", { Parent = new("Frame", { Parent = pillGui, Size = UDim2.new(1, 0, 0.55, 0), BackgroundColor3 = white, BorderSizePixel = 0, ZIndex = 200 }, { corner(16) }), Rotation = 90, Transparency = numSeq({ 0, 0.8, 1, 1 }) })
        new("UIGradient", { Parent = new("Frame", { Parent = pillGui, Size = UDim2.fromScale(1, 1), BackgroundColor3 = white, BorderSizePixel = 0, ZIndex = 200 }, { corner(16) }), Rotation = 35, Transparency = numSeq({ 0, 0.85, 0.3, 0.96, 0.45, 1, 1, 1 }) })
        new("UIGradient", { Parent = new("Frame", { Parent = pillGui, Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(245, 245, 245), BorderSizePixel = 0, ZIndex = 200 }, { corner(16) }), Rotation = 90, Transparency = numSeq({ 0, 1, 0.45, 0.9, 1, 0.72 }) })
    end
    local pillInner = new("Frame", { Parent = pillGui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -4, 1, -4), BackgroundTransparency = 1, ZIndex = 201 }, { corner(14) })
    local pillStroke = stroke(pillInner, white, 1.4, 0.1)
    new("UIGradient", { Parent = pillStroke, Rotation = 90, Color = ColorSequence.new(white, rgb(130, 130, 130)), Transparency = numSeq({ 0, 0, 0.5, 0.65, 1, 0 }) })
    local pillLogo = miniLogo
        and new("ImageLabel", { Parent = pillGui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(44, 44), BackgroundTransparency = 1, Image = miniLogo, ScaleType = Enum.ScaleType.Fit, ZIndex = 203 })
        or new("TextLabel", { Parent = pillGui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1, Text = brandShort, Font = fnk, TextSize = 20, TextColor3 = white, ZIndex = 203 })
    local pillHit = new("TextButton", { Parent = pillGui, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 205 })

    local ghost = new("Frame", { Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = colors.win, BorderSizePixel = 0, Visible = false, ZIndex = 150 }, { corner(8) })
    local ghostSt = stroke(ghost, rgb(38, 38, 38), 1)
    local ghostLogo = logoA
        and new("ImageLabel", { Parent = ghost, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.52, 0.32), BackgroundTransparency = 1, Image = logoA, ScaleType = Enum.ScaleType.Fit, ZIndex = 151 })
        or new("TextLabel", { Parent = ghost, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.3), BackgroundTransparency = 1, Text = brandTitle, Font = fnk, TextSize = 24, TextColor3 = white, ZIndex = 151 })
    if glowA then addGlow(ghost, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.2, 1.2), ImageTransparency = 0.75, ZIndex = 150 }) end

    local function setGhostAlpha(val, d)
        local prop = ghostLogo:IsA("ImageLabel") and "ImageTransparency" or "TextTransparency"
        if d then tween(ghostLogo, d, { [prop] = val }, Enum.EasingStyle.Quad) else ghostLogo[prop] = val end
    end

    local open, token, animating = false, 0, false
    local homePos = root.Position
    local function animTime(x) return math.max(x * animMul, 0.01) end

    local function setOpen(v)
        token += 1
        local my = token
        open = v
        ctx.closeDrops()
        if not animating and root.Visible then homePos = root.Position end
        animating, rt._animating = true, true

        local a, s, g0 = pillGui.AbsolutePosition, pillGui.AbsoluteSize, gui.AbsolutePosition
        local pillPos = UDim2.fromOffset(a.X - g0.X + s.X / 2, a.Y - g0.Y + s.Y / 2)
        local pSize = UDim2.fromOffset(rw * fit.Scale, rh * fit.Scale)
        if animMul == 0 then
            root.Position, pop.Scale, root.Visible, pillGui.Visible, pillSc.Scale, ghost.Visible = homePos, 1, v, not v, pillBase, false
            animating, rt._animating = false, false
            return
        end

        pop.Scale = 1
        if v then
            if pillGui.Visible then tween(pillSc, animTime(0.12), { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In) end
            task.delay(animTime(0.12), function() if token == my then pillGui.Visible = false end end)
            ghost.Position, ghost.Size, ghost.BackgroundTransparency, ghostSt.Transparency, ghost.Visible = pillPos, UDim2.fromOffset(52, 52), 0, 0, true
            setGhostAlpha(0)
            tween(ghost, animTime(0.32), { Position = homePos, Size = pSize }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
            setGhostAlpha(0.6, animTime(0.3))
            task.delay(animTime(0.3), function()
                if token ~= my then return end
                root.Position, root.Visible = homePos, true
                tween(ghost, animTime(0.16), { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
                setGhostAlpha(1, animTime(0.12))
                tween(ghostSt, animTime(0.16), { Transparency = 1 }, Enum.EasingStyle.Quad)
                winStroke.Color, winStroke.Thickness = ctx.acc, 1.6
                tween(winStroke, animTime(0.9), { Color = rgb(38, 38, 38), Thickness = 1 }, Enum.EasingStyle.Quad)
                pcall(brandIntro)
                task.delay(animTime(0.17), function() if token == my then ghost.Visible, animating, rt._animating = false, false, false end end)
            end)
        else
            homePos = root.Position
            root.Visible = false
            ghost.Position, ghost.Size, ghost.BackgroundTransparency, ghostSt.Transparency, ghost.Visible = homePos, pSize, 0, 0, true
            setGhostAlpha(0.6)
            tween(ghost, animTime(0.28), { Position = pillPos, Size = UDim2.fromOffset(52, 52) }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
            setGhostAlpha(0, animTime(0.25))
            task.delay(animTime(0.24), function()
                if token ~= my then return end
                pillGui.Visible, pillSc.Scale = true, pillBase * 1.25
                tween(pillSc, animTime(0.45), { Scale = pillBase }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
            end)
            task.delay(animTime(0.29), function() if token == my then ghost.Visible, animating, rt._animating = false, false, false end end)
        end
    end

    function rt:toggle() setOpen(not open) end
    function rt:set_open(v) setOpen(v == true) end
    function rt:reset_position()
        homePos = UDim2.fromScale(0.5, 0.5)
        if not animating then tween(root, 0.4, { Position = homePos }, Enum.EasingStyle.Quint) end
        pillGui.Position = UDim2.new(1, -44, 0.5, 0)
        rt._flags.NSMW_UI_FabPos = nil
    end

    closeBtn.Activated:Connect(function() rt:unload() end)
    minBtn.Activated:Connect(function() setOpen(false) end)

    do
        local dragging, startIn, startPos, dragInp, moved = false, nil, nil, nil, false
        pillHit.InputBegan:Connect(function(i)
            if not isPress(i) then return end
            dragging, startIn, startPos, dragInp, moved = true, i.Position, pillGui.Position, i, false
            tween(pillSc, 0.12, { Scale = pillBase * 0.95 })
        end)
        connect(UIS.InputChanged, function(i)
            if dragging and isMove(i) and sameDrag(dragInp, i) then
                local d = i.Position - startIn
                if d.Magnitude > 6 then moved = true end
                if moved then pillGui.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y) end
            end
        end)
        connect(UIS.InputEnded, function(i)
            if dragging and isPress(i) and sameDrag(dragInp, i) then
                dragging, dragInp = false, nil
                tween(pillSc, 0.3, { Scale = pillBase }, Enum.EasingStyle.Back)
                if not moved then setOpen(true) end
                rt._flags.NSMW_UI_FabPos = string.format("%f,%d,%f,%d", pillGui.Position.X.Scale, pillGui.Position.X.Offset, pillGui.Position.Y.Scale, pillGui.Position.Y.Offset)
            end
        end)
        pillHit.MouseEnter:Connect(function() if pillGui.Visible then tween(pillLogo, 0.3, { Size = UDim2.fromOffset(46, 46) }, Enum.EasingStyle.Back); tween(pillStroke, 0.25, { Thickness = 1.8 }) end end)
        pillHit.MouseLeave:Connect(function() if pillGui.Visible then tween(pillLogo, 0.3, { Size = UDim2.fromOffset(42, 42) }); tween(pillStroke, 0.25, { Thickness = 1.4 }) end end)
    end

    connect(UIS.InputBegan, function(i, gp)
        if gp or ctx.capturing then return end
        if i.KeyCode == toggleKey or (rt._flags.NSMW_UI_ToggleKey and i.KeyCode.Name == rt._flags.NSMW_UI_ToggleKey) then setOpen(not open) end
    end)

    do
        local dragging, startIn, startPos, dragInp = false, nil, nil, nil
        new("TextButton", { Parent = head, Size = UDim2.new(1, -260, 1, 0), BackgroundTransparency = 1, Text = "", ZIndex = 3 }).InputBegan:Connect(function(i)
            if isPress(i) then dragging, startIn, startPos, dragInp = true, i.Position, root.Position, i end
        end)
        connect(UIS.InputChanged, function(i)
            if dragging and isMove(i) and sameDrag(dragInp, i) then
                local d = i.Position - startIn
                root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
                homePos = root.Position
            end
        end)
        connect(UIS.InputEnded, function(i) if dragging and isPress(i) and sameDrag(dragInp, i) then dragging, dragInp = false, nil end end)
    end

    do
        local grip = new("TextButton", { Parent = win, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 1, -4), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, Text = "", ZIndex = 20 })
        for k = 0, 2 do new("Frame", { Parent = grip, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -k * 4, 1, 0), Size = UDim2.fromOffset(2, 4 + k * 4), BackgroundColor3 = colors.faint, BorderSizePixel = 0, ZIndex = 21 }) end
        local dragging, startIn, w0, h0, dragInp = false, nil, 0, 0, nil
        grip.InputBegan:Connect(function(i) if isPress(i) then dragging, startIn, w0, h0, dragInp = true, i.Position, rw, rh, i end end)
        connect(UIS.InputChanged, function(i)
            if dragging and isMove(i) and sameDrag(dragInp, i) then
                local d = (i.Position - startIn) / math.max(fit.Scale, 0.01)
                rw, rh = math.clamp(math.floor(w0 + d.X * 2), minW, maxW), math.clamp(math.floor(h0 + d.Y * 2), minH, maxH)
                root.Size = UDim2.fromOffset(rw, rh)
            end
        end)
        connect(UIS.InputEnded, function(i)
            if dragging and isPress(i) and sameDrag(dragInp, i) then
                dragging, dragInp = false, nil
                rt._flags.NSMW_UI_W, rt._flags.NSMW_UI_H = rw, rh
                markChanged()
                refit()
            end
        end)
    end

    pcall(function()
        local a, b, c, d = tostring(rt._flags.NSMW_UI_FabPos or ""):match("^([%d%.%-]+),([%d%-]+),([%d%.%-]+),([%d%-]+)$")
        if a then pillGui.Position = UDim2.new(tonumber(a), tonumber(b), tonumber(c), tonumber(d)) end
    end)

    function rt:unload()
        if rt._unloaded then return end
        rt._unloaded, rt._autosave = true, false
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        table.clear(conns)
        for _, m in ipairs(rt._allToggles) do pcall(function() if m:get_value() then m:set_value(false) end end) end
        setOpen(false)
        task.delay(0.35, function() pcall(function() gui:Destroy() end) end)
    end

    pcall(function() getgenv().nsmwTestUiRef = rt end)
    task.spawn(function()
        task.wait(0.15)
        if rt._unloaded then return end
        pillSc.Scale = 0
        pcall(setOpen, true)
        task.wait(0.45)
        if rt._unloaded then return end
        pcall(function()
            if not gui.Parent then gui.Parent = lp:FindFirstChildOfClass("PlayerGui") or game:GetService("CoreGui") end
            gui.Enabled, gui.DisplayOrder = true, 250
            root.Visible, root.Position, body.Visible, win.Visible, win.BackgroundTransparency, pop.Scale = true, UDim2.fromScale(0.5, 0.5), true, true, 0, 1
            if fit.Scale <= 0.05 then fit.Scale = 0.85 end
        end)
    end)

    return rt
end

pcall(function() getgenv().nsmwTestUiLib = Library end)
return Library
