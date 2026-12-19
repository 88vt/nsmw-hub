-- In-memory filesystem and UI; does not touch account files or the live rig.
local source = readfile("games/evade.luau")
local function part(first, last)
    local start = assert(source:find(first, 1, true))
    return source:sub(start, assert(source:find(last, start, true)) - 1)
end
local code = part("local saved = {favorites", "local function buildCollection(")
    .. part('do\n    local group = section(T.Cos, "Outfit presets', "T.Inv:set_single_column")
    .. "return saved, toggleFavorite"
local file, callbacks, applied, warnings = nil, {}, {}, 0
local env = setmetatable({
    LP = { UserId = 1 },
    T = {},
    tagBox = {},
    cosSlot = { Cosmetics = "CosmeticSlot_1" },
    S = { cosWornOrder = { 11, 22 }, tagText = "demo", cosSetSlot = true, refreshSoon = function() end },
    section = function()
        return {
            create_dropdown = function(_, opts)
                callbacks.slot = opts.callback
            end,
            create_button = function(_, opts)
                callbacks[opts.button_text] = opts.callback
            end,
        }
    end,
    gui = {
        notify = function()
            warnings += 1
        end,
    },
    textLabel = function()
        return nil, function() end
    end,
    isfile = function()
        return file ~= nil
    end,
    readfile = function()
        return file
    end,
    writefile = function(_, data)
        file = data
    end,
    cosPrune = function() end,
    wornName = tostring,
    cosRig = function()
        return true
    end,
    itemTable = function()
        return { [11] = true, [22] = true }
    end,
    hasCategory = function(e)
        return e
    end,
    cosClearAll = function()
        table.clear(applied)
    end,
    cosToggle = function(id)
        table.insert(applied, id)
        return true
    end,
}, { __index = getfenv() })
local function load()
    return setfenv(assert(loadstring(code)), env)()
end
local _, favorite = load()
favorite(11)
callbacks.slot("3")
callbacks.Save()
local saved, reloaded = load()
assert(saved.favorites["11"] and not saved.favorites["22"])
reloaded(11)
assert(not load().favorites["11"])
callbacks.slot("3")
callbacks.Apply()
assert(table.concat(applied, ",") == "11,22" and env.S.cosSetSlot and env.tagBox.Text == "demo")
callbacks.Delete()
assert(not load().outfits["3"] and warnings == 0)
file = "invalid"
load()
callbacks.Save()
assert(file == "invalid" and warnings == 1)
print("Evade collection checks passed")
