# Run with: ./tests/anime-safety.ps1 [path-to-luau.exe]
param([string]$Luau = 'luau')
$ErrorActionPreference = 'Stop'
$source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '../games/anime.luau'))
$check = @'
-- Offline only. No Roblox, HTTP, background execution or config files.
local env, controls, saved, pending, closed = {}, {}, nil, {}, 0
local now = 0
local os = setmetatable({ clock = function() return now end }, { __index = os })
local mineData = {}
local playerData = { MineGame = mineData, Money = 100 }
local entries = {
    { Kind = 'Character', Key = 'First', Name = 'First', Count = 1, Worth = 10 },
    { Kind = 'Ore', Key = 'Stone', Count = 100, Worth = 5000 },
    { Kind = 'Character', Key = 'Second', Name = 'Second', Count = 2, Worth = 30 },
}
local modules = {
    GameState = { GetData = function() return playerData end },
    MineConfig = { GetOreDef = function(key) return key == 'Stone' and {} or nil end },
    MineInventory = { Collect = function() return entries end },
}
local function getgenv() return env end
local function require(module) return module or {} end
local function readfile() return '{}' end
local function writefile(_, body) assert(body == '{}') end
local function noop() end
local labels = {}
local function control(_, cfg) controls[cfg.Key or cfg.Text or cfg.Label] = cfg.Callback end
local widget = {
    CreateTab = function(self) return self end, CollapsingHeader = function(self) return self end,
    Label = function(_, cfg) labels[cfg.Text] = cfg return cfg end,
    Button = control, Checkbox = control, Combo = control,
    Separator = noop, InputText = function(_, cfg) controls[cfg.PlaceHolder] = cfg.Callback end,
    SetOpen = noop, Remove = function() closed += 1 end,
}
local pg = { GetFullName = function() return 'mock' end }
local game = { GetService = function() return {
    LocalPlayer = { FindFirstChildOfClass = function() return pg end }, Modules = modules,
    InputBegan = { Connect = function() return { Disconnect = noop } end },
    JSONEncode = function(_, t) saved = t return '{}' end,
    JSONDecode = function() return { webhookUrl = 'legacy', webhookOn = true } end,
} end }
local task = {
    defer = function(t) pending[t] = true end,
    cancel = function(t) pending[t] = nil end,
}
env.ImGui = { ScreenGui = { Parent = pg, GetDescendants = function() return {} end } }
env.NSMW_UI = { window = function() return widget end, about = noop, tabs = noop }
local function loadSession()
'@
$checks = @'
end
widget.SetOpen = function() error('simulated window failure') end
loadSession()
assert(env.NSMW_ANIME.dead and not next(pending) and closed == 1, 'startup must fail closed')
widget.SetOpen = noop
loadSession()
local s = env.NSMW_ANIME
assert(not s.dead and next(pending), 'missing mock session')
mineData.Chest = { Stone = { Amount = 20 }, First = 999 }
s.sampleIncome()
assert(s.income.ore == 20, 'counted character drops or skipped chest without bag')
now = 20
mineData.Chest.Stone = nil
mineData.Ores = { Stone = 40 }
s.sampleIncome()
assert(not s.mineOn and s.income.orePerMin == 60, 'idle ore rate or chest transfer counted wrong')
now = 40
mineData.Ores.Stone = 10
s.sampleIncome()
assert(s.income.orePerMin == 0 and #s.income.oreHist == 1, 'removal leaves a stale ore rate')
controls['Refresh collection']()
local collection = labels['Loading inventory...']
assert(collection.Text:find('2 stacks | 3 copies', 1, true)
    and collection.Text:find('1. First', 1, true), 'game rank or character totals wrong')
controls['Sort by'](nil, 'Stack worth')
assert(collection.Text:find('1. Second', 1, true) and entries[1].Key == 'First', 'sell sort mutated game entries or sorted wrong')
assert(s.loadConfig() and s.webhookUrl == '' and not s.webhookOn, 'restored legacy credentials')
local function setUrl(url)
    controls['https://discord.com/api/webhooks/...'](nil, url)
    controls['Set URL for this session']()
end
local url = 'https://discord.com/api/webhooks/123/mock_token-A'
setUrl(url)
assert(s.webhookUrl == url and not s.notify('test', true), 'alerts bypassed consent')
controls.webhookOn(nil, true)
assert(s.saveConfig() and saved.webhookUrl == nil and saved.webhookOn == nil, 'secret saved')
assert(s.notify('test'))
controls.webhookOn(nil, false)
assert(#s.webhookQueue == 0 and s.webhookStats.queued == 0, 'pending alert after opt-out')
controls.webhookOn(nil, true)
assert(s.notify('test'))
setUrl('https://discord.com.invalid/api/webhooks/123/mock')
assert(s.webhookUrl == '' and #s.webhookQueue == 0, 'invalid destination or stale queue')
setUrl(url)
assert(s.notify('test'))
controls['PANIC OFF (end session and close window)']()
s.teardown()
assert(s.dead and closed == 2 and not next(pending), 'session not stopped exactly once')
assert(not (s.autoChest or s.autoClaim or s.autoEquip or s.autoPickaxe), 'default toggles still on')
assert(s.webhookUrl == '' and not s.webhookOn and #s.webhookQueue == 0, 'webhook not cleared')
print('PASS: startup failure, idle ore rate, collection, config privacy, webhook consent, destination, panic shutdown')
'@
$temp = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($temp, "$check`n$source`n$checks")
    & $Luau $temp
    if ($LASTEXITCODE) { throw 'Anime safety check failed' }
} finally {
    Remove-Item -LiteralPath $temp
}
