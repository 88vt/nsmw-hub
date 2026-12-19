-- Run on a live R6 rig with these previews loaded and a local Unusual selected.
local s = getgenv().NSMW_EVADE
local slot = "UnusualSlot"
local previous = assert(s.unusualId)
local original = assert(s.equipOrig[slot])
local function selectItem(id)
    assert(s.api.writeSlot(slot, id))
    s.syncUnusual()
    assert(s.api.slotValue(slot) == id)
end
local ok, err = pcall(function()
    for _, id in ipairs({ 432, 463, 1626 }) do
        assert(id ~= original)
        selectItem(id)
        local parts = assert(s.cosWorn[id], s.cosError)
        assert(#parts > 0)
        selectItem(nil)
        assert(not s.cosWorn[id] and not parts[1].Parent)
    end
    selectItem(original)
    assert(s.unusualId == nil)
end)
selectItem(previous)
assert(ok, err)
