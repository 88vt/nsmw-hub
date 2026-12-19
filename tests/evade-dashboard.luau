-- Isolated dashboard navigation and shop filters. No live purchases or UI changes.
local source = readfile("games/evade.luau")
local function extract(first, last)
    local start = assert(source:find(first, 1, true))
    return source:sub(start, assert(source:find(last, start, true)) - 1)
end
local nav, spacer = {}, {}
local env = setmetatable({
    gui = {
        close_all_dropdowns = function() end,
        select_inline = function(b, on)
            b.selected = on
        end,
    },
    S = {},
    hbox = function()
        return nav
    end,
    btnIn = function(_, _, cfg)
        return cfg
    end,
}, { __index = getfenv() })
local dashboard = setfenv(
    assert(loadstring(extract("local function dashboard(", "local function metrics(") .. "return dashboard")),
    env
)()
local tab = {
    set_single_column = function() end,
    create_group = function()
        return {
            card = {},
            _row = function(h)
                assert(h == 10)
                return spacer
            end,
        }
    end,
}
local _, page = dashboard(tab, "Event", { "Overview", "Shop" })
assert(spacer.LayoutOrder > 50 and nav.LayoutOrder > spacer.LayoutOrder)
local a, b, c = page("Overview"), page("Overview", "Details"), page("Shop")
assert(a.card.Visible and b.card.Visible and not c.card.Visible)
c.reveal()
assert(not a.card.Visible and not b.card.Visible and c.card.Visible)
a.reveal()
assert(a.card.Visible and b.card.Visible and not c.card.Visible)
local apply = assert(
    loadstring(
        "return function(shopRows, tierFilter, query)\n"
            .. extract("local function filterShop()", "local tierPicker =")
            .. "filterShop() end"
    )
)()
local rows = {}
for i, name in ipairs({ "Ice Star", "Star [Blue]" }) do
    table.insert(rows, { kind = "head", row = {} })
    table.insert(rows, { kind = "item", row = {}, index = i, name = { Text = name } })
end
for _, case in ipairs({
    { "All tiers", "star", true, true },
    { "Tier 1", "", true, false },
    { "All tiers", "[", false, true },
    { "Tier 1", "blue", false, false },
}) do
    apply(rows, case[1], case[2])
    for i, r in ipairs(rows) do
        assert(r.row.Visible == case[2 + math.ceil(i / 2)])
    end
end
local survival = extract("local downSince, downCharacter", "local function shown(node)")
local update = assert(loadstring(survival .. "return function(...) updateDowned(...); return downSince end"))()
assert(update(1, true, 10) == 10 and update(1, true, 15) == 10)
assert(update(2, true, 20) == 20 and update(2, false, 22) == nil)
assert(update(2, true, 30) == 30 and update(nil, nil, 31) == nil)
local notices = {}
env.gui.notify = function(_, msg)
    table.insert(notices, msg.text)
end
local alert = setfenv(
    assert(
        loadstring(
            "local lastOffer = {}\n"
                .. extract("local function alertOffer(", "local function offers(root")
                .. "return alertOffer"
        )
    ),
    env
)()
alert("Revive", true, false, 1, 0)
alert("Revive", true, false, nil, 2)
assert(#notices == 0)
alert("Revive", true, true, 1, 0)
alert("Revive", true, true, 1, 0)
assert(#notices == 1 and notices[1] == "Watch Ad. Confirm in Evade.")
alert("Respawn", true, false, 1, 1)
alert("Revive", false, false)
alert("Revive", true, true, 1, 1)
assert(#notices == 3 and notices[3] == "1 Voucher or Watch Ad. Confirm in Evade.")

local playerGui = {}
env.LP = { PlayerGui = playerGui }
local function node(class, parent, props)
    local n = { Parent = parent, Visible = true, Enabled = true }
    for k, v in pairs(props or {}) do
        n[k] = v
    end
    function n:IsA(want)
        return class == want
            or want == "GuiObject"
            or (want == "GuiButton" and (class == "TextButton" or class == "ImageButton"))
    end
    return n
end
local offer = setfenv(
    assert(loadstring(extract("local function shown(node)", "local function respawnUI()") .. "return offer")),
    env
)()
local hiddenParent = node("Frame", playerGui, { Visible = false })
assert(offer(node("TextButton", playerGui, { Interactable = true, Active = true })) == "Offered")
assert(offer(node("TextButton", playerGui, { Interactable = true, Active = true, Visible = false })) == "Not shown")
assert(offer(node("TextButton", hiddenParent, { Interactable = true, Active = true })) == "Not shown")
assert(offer(node("TextButton", playerGui, { Interactable = false, Active = true })) == "Disabled")
assert(offer(node("TextButton", playerGui, { Interactable = true, Active = false })) == "Disabled")

for i = #notices, 1, -1 do
    notices[i] = nil
end
local state = { ready = true, balance = 0, available = true, costs = { Revive = 1, Respawn = 2 }, failPurchase = false }
local purchases, fired = {}, 0
env.read = function(name, method, arg)
    if name ~= "Revives" then
        return nil
    end
    if method == "IsReady" then
        return state.ready
    end
    if method == "Balance" then
        return state.balance
    end
    if method == "Cost" then
        return state.costs[arg]
    end
    if method == "IsAvailable" then
        return state.available
    end
    if method == "Purchase" then
        if state.failPurchase then
            error("purchase failed")
        end
        table.insert(purchases, arg)
    end
end
env.offer = function(button)
    return button and button.state or "Not shown"
end
env.firesignal = function(signal)
    fired += 1
end
local auto = setfenv(
    assert(
        loadstring(
            "local autoLast = 0\nlocal autoTried = {}\n"
                .. extract("local function pressOffer(", "local function alertOffer(")
                .. "return {tryAuto = tryAuto, reset = function() table.clear(autoTried); autoLast = 0 end}"
        )
    ),
    env
)()
local voucher = { state = "Offered", Activated = {} }
local ad = { state = "Offered", Activated = {} }
env.S.autoSelfRevive, env.S.autoSpawnRespawn, env.S.autoWatchAd = true, false, false

state.balance = 1
assert(auto.tryAuto("Revive", voucher, ad) == true)
assert(#purchases == 1 and purchases[1] == "Revive" and fired == 0)
assert(#notices == 1 and notices[1] == "Requested via Evade with 1 Voucher.")
assert(auto.tryAuto("Revive", voucher, ad) == false and #purchases == 1)
auto.reset()
env.S.autoSelfRevive = false
assert(auto.tryAuto("Revive", voucher, ad) == false and #purchases == 1 and fired == 0)
auto.reset()
env.S.autoSelfRevive, env.S.autoWatchAd = true, true

state.balance = 0
voucher.state = "Not shown"
assert(auto.tryAuto("Revive", voucher, ad) == true and fired == 1 and #purchases == 1)
assert(#notices == 2 and notices[2] == "Opening Watch Ad.")
assert(auto.tryAuto("Revive", voucher, ad) == false and fired == 1)
auto.reset()
ad.state = "Disabled"
assert(auto.tryAuto("Revive", voucher, ad) == false and fired == 1)
auto.reset()
state.ready = false
assert(auto.tryAuto("Revive", voucher, ad) == false and fired == 1 and #purchases == 1)
auto.reset()
state.ready, state.balance, state.available, ad.state = true, 2, true, "Offered"
voucher.state = "Not shown"
assert(auto.tryAuto("Revive", voucher, ad) == true and #purchases == 2 and fired == 1)
auto.reset()
state.available = false
assert(auto.tryAuto("Revive", voucher, { state = "Not shown", Activated = {} }) == false and #purchases == 2)
auto.reset()
state.available, voucher.state, state.failPurchase = true, "Offered", true
assert(auto.tryAuto("Revive", voucher, ad) == true and #purchases == 2)
assert(string.find(notices[#notices], "^Request failed: ", 1) ~= nil)
auto.reset()
state.failPurchase = false
env.S.autoSelfRevive, env.S.autoSpawnRespawn, env.S.autoWatchAd = false, true, false
state.balance, voucher.state, ad.state = 2, "Offered", "Not shown"
assert(auto.tryAuto("Respawn", voucher, ad) == true and purchases[#purchases] == "Respawn")
auto.reset()
state.balance = 1
assert(auto.tryAuto("Respawn", voucher, ad) == false)

print("Evade dashboard checks passed")
