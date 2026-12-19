-- Run with readfile access to games/evade.luau. No live character or remote calls.
local src = readfile("games/evade.luau")
local function segment(first, last)
    local start = assert(src:find(first, 1, true))
    return src:sub(start, assert(src:find(last, start, true)) - 1)
end
local env = setmetatable({ S = { moveStats = {} } }, { __index = getfenv() })
local function run(code)
    setfenv(assert(loadstring(code)), env)()
end
run(segment("function S.syncEmoteSpeed()", "function stopEmote()"))
local s = env.S
local stats = {
    SpeedChange = function(self, key, v)
        self[key] = v
    end,
}
s.emoteOwner = { Movement = { MoveStats = stats } }
for _, speed in ipairs({ 0, 0.2, 1 }) do
    s.emoteSpeed = speed
    s.syncEmoteSpeed()
    assert(stats.NSMWEmote == speed)
end
s.moveStats.noEmoteSlow = true
s.syncEmoteSpeed()
assert(stats.NSMWEmote == nil)
s.moveStats.noEmoteSlow = false
s.syncEmoteSpeed()
s.emoteOwner = nil
s.syncEmoteSpeed()
assert(stats.NSMWEmote == nil)

local now, calls = 10, 0
local pos = Vector3.new(20, 0, 0)
local elf = {
    IsDescendantOf = function()
        return true
    end,
    GetAttribute = function()
        return 6
    end,
}
local lc = { PrimaryPart = { Position = Vector3.zero } }
s.eventAutoCollect, s.eventSkip, s.eventElfTouched = true, {}, {}
env.os = {
    clock = function()
        return now
    end,
}
env.alive = function()
    return true
end
env.task = { wait = coroutine.yield }
env.loop = function(fn)
    env.step = coroutine.wrap(fn)
end
env.localChar = function()
    return lc
end
env.humanoid = function()
    return { Health = 100 }
end
env.isRagdolled = function()
    return false
end
env.macroActive = env.isRagdolled
env.findNearBot = env.isRagdolled
env.findElf = function()
    return elf, pos
end
env.partPos = function()
    return pos
end
env.teleportTo = function()
    calls += 1
    return true
end
run(segment("local function clearTarget()", "pcall(syncEvent)"))
env.step()
for i = 0, 16 do
    now = 10 + i / 4
    env.step()
    assert(not s.eventElfTouched[elf])
end
assert(calls == 4 and s.eventSkip[elf] and not s.eventTarget)
now = 26
lc.PrimaryPart.Position = pos
env.step()
assert(s.eventElfTouched[elf] and calls == 4)
print("Evade playback and event checks passed")
