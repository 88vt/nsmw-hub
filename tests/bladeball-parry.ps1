param([string]$Luau = 'luau')
$ErrorActionPreference = 'Stop'
$source = Get-Content (Join-Path $PSScriptRoot '../games/bladeball.luau') -Raw
$start = $source.IndexOf('local singularityOwner, singularityUntil')
$test = @'
local lp, os = {Character = {}}, {clock = function() return 10 end}
local name, ready = 'Dash', true
local function equippedAbility() return name end
local function abilityReady() return ready end
local function L() end
'@ + "`n" + $source.Substring($start, $source.IndexOf('local spamHeld', $start) - $start) + @'
pauseForSingularity()
assert(not singularityActive(10))
name = 'Singularity'
assert(not singularityActive(10))
pauseForSingularity()
assert(singularityActive(10) and singularityActive(14.9))
ready = false
assert(not singularityActive(15))
pauseForSingularity()
ready = true
assert(not singularityActive(10))
pauseForSingularity()
lp.Character = {}
assert(not singularityActive(11))
pauseForSingularity()
assert(not singularityActive(15.5))
print('Singularity pause OK')
'@
$start = $source.IndexOf('local function root()')
$test += "`n" + @'
local function node(t)
    function t:FindFirstChild(name) return self[name] end
    t.FindFirstChildOfClass = t.FindFirstChild
    return t
end
local area = {CFrame = {PointToObjectSpace = function(_, p) return p end},
    Size = setmetatable({}, {__div = function() return {X=48,Y=37,Z=86} end}),
    IsA = function(_, class) return class == 'BasePart' end}
local workspace = node({Balls={},TrainingBalls={},Spawn=node({LobbyTraining=node({TrainingArea=area})})})
local pos = {X=0,Y=0,Z=0}
local ch = node({Parent={Name='Dead'}, Humanoid={Health=100}, HumanoidRootPart={Position=pos}})
lp.Character = ch
'@ + "`n" + $source.Substring($start, $source.IndexOf('local function charAttr', $start) - $start) + @'
local r,h,balls,training = root()
assert(r and h and training and balls == workspace.TrainingBalls)
for _,axis in ipairs({'X','Y','Z'}) do
    pos[axis] = -100
    assert(root() == nil)
    pos[axis] = 0
end
ch.Humanoid.Health = 0
assert(root() == nil)
ch.Humanoid.Health = 100
ch.Parent.Name = 'Alive'
r,h,balls,training = root()
assert(r and h and not training and balls == workspace.Balls)
ch.Parent.Name = 'Dead'
workspace.TrainingBalls = nil
assert(root() == nil)
print('Lobby training OK')
'@
$file = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($file, $test)
    & $Luau $file
    if ($LASTEXITCODE) { throw 'Parry check failed' }
} finally { Remove-Item $file }
