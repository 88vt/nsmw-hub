-- Standalone check: luau games/buildanai.luau
local factors = { [""] = 1, K = 1e3, M = 1e6, B = 1e9, T = 1e12 }
local function amount(text)
    local digits, suffix = text:upper():match("^%s*%$?([%d,]+%.?%d*)%s*([KMBT]?)%s*$")
    if not digits then
        return
    end
    if digits:find(",") then
        local groups = digits:match("^%d%d?%d?(,[%d,]*)")
        if not groups or groups:gsub(",%d%d%d", "") ~= "" then
            return
        end
        digits = digits:gsub(",", "")
    end
    local n = tonumber(digits)
    if n and n * factors[suffix] < math.huge then
        return n * factors[suffix]
    end
end

local powerUnits = { [""] = 1, K = 1e3, M = 1e6, G = 1e9 }
local function powerSide(text)
    local digits, unit = text:match("^%s*([%d,]+%.?%d*)%s*([KMGkmg]?)%s*[Ww]%s*$")
    local hasWatt = digits ~= nil
    if not digits then
        digits = text:match("^%s*([%d,]+%.?%d*)%s*$")
    end
    if not digits then
        return
    end
    local value = amount(digits)
    if value then
        return value, unit and unit:upper() or "", hasWatt
    end
end

local function power(text)
    if type(text) ~= "string" then
        return
    end
    local usedText, capText = text:match("^(.-)%s*/%s*(.-)$")
    if not usedText then
        return
    end
    local used, usedUnit, usedWatt = powerSide(usedText)
    local cap, capUnit, capWatt = powerSide(capText)
    if not used or not cap or (not usedWatt and not capWatt) then
        return
    end
    usedUnit = usedWatt and usedUnit or capUnit
    capUnit = capWatt and capUnit or usedUnit
    used, cap = used * powerUnits[usedUnit], cap * powerUnits[capUnit]
    if cap > 0 then
        return used, cap, used / cap * 100
    end
end

local function maxUnits(cash, price, available, watts, reserve)
    if not cash or not price or price <= 0 or not available or not watts or not reserve then
        return
    end
    if available < reserve then
        return 0
    end
    return math.floor(math.min(cash / price, watts > 0 and (available - reserve) / watts or math.huge))
end

local function status(load, warning, critical)
    if not load then
        return "Waiting"
    end
    if load > 100 then
        return "Over capacity"
    end
    if load == 100 then
        return "At capacity"
    end
    if load >= critical then
        return "Critical"
    end
    if load >= warning then
        return "Warning"
    end
    return "Safe"
end

local function duration(seconds)
    local s = math.floor(seconds)
    return string.format("%02d:%02d:%02d", s // 3600, s // 60 % 60, s % 60)
end

local function estimate(cash, target, rate)
    if not cash or not target or target <= 0 then
        return "—"
    end
    if cash >= target then
        return "Reached"
    end
    if not rate or rate <= 0 then
        return "—"
    end
    return duration(math.ceil((target - cash) * 60 / rate))
end

local function windowChange(history, now, cash, minutes)
    if not cash then
        return
    end
    local cutoff = now - minutes * 60
    for i = #history, 1, -1 do
        local sample = history[i]
        if sample.at <= cutoff then
            if sample.cash and cutoff - sample.at < 7 then
                return cash - sample.cash
            end
            return
        end
    end
end

local function total(a, count, b, extra)
    if not a or (extra > 0 and not b) then
        return nil
    end
    return a * count + (b or 0) * extra
end

local function fits(cash, cost, free, draw, reserve)
    if not cash or not cost or not free or not draw or not reserve then
        return nil
    end
    return cash >= cost and free >= draw + reserve
end

local function trainingTimer(title, clock)
    if title ~= "TEST IN" then
        return nil
    end
    local m, s = clock:match("^(%d+):(%d%d)$")
    if m and tonumber(s) < 60 then
        return tonumber(m) * 60 + tonumber(s)
    end
end

local function gradeOf(text)
    local upper = text:upper()
    return upper:match("%f[%a]GRADE%s*[:%-]?%s*([SABCDF])%f[%A]") or upper:match("%f[%a]([SABCDF])%s+GRADE%f[%A]")
end

local function runProgress(line)
    local name, pct = line:match("^(.+)%s+([%d.]+)%%$")
    local value = tonumber(pct)
    if value and value <= 100 then
        return name, value
    end
end

local function runStats(run, now, score, percent, tf)
    if tf == 0 then
        return nil, nil, nil
    end
    local seconds = now - run.start
    if seconds < 5 then
        return nil, nil, nil
    end
    local rate = score and run.score and (score - run.score) * 60 / seconds or nil
    local delta = percent - run.percent
    local eta = delta > 0 and math.ceil((100 - percent) * seconds / delta) or nil
    local efficiency = rate and tf and tf > 0 and tf == run.tf and rate / tf or nil
    return rate, eta, efficiency
end

local function breakerState(watch, now, hudVisible, off, watts)
    if off then
        local changed = not watch.off
        watch.off, watch.clearSince = off, nil
        return off, changed and "off" or nil
    end
    if not watts or (watch.off and not hudVisible) then
        watch.clearSince = nil
        return "Unknown"
    end
    if watch.off then
        watch.clearSince = watch.clearSince or now
        if now - watch.clearSince < 3 then
            return "Checking"
        end
        if watts == 0 then
            return "No load"
        end
        watch.off, watch.clearSince = nil, nil
        return "Active", "clear"
    end
    return watts > 0 and "Active" or "Idle"
end

local function read(parent, name, includeHidden)
    local field = parent and parent:FindFirstChild(name)
    if not field or not field:IsA("TextLabel") then
        return ""
    end
    if includeHidden then
        return field.ContentText
    end
    local node = field
    while node and node:IsA("GuiObject") do
        if not node.Visible then
            return ""
        end
        node = node.Parent
    end
    if node and node:IsA("ScreenGui") and not node.Enabled then
        return ""
    end
    return field.ContentText
end

local function powerReading(used, cap, plate)
    used, cap = tonumber(used), tonumber(cap)
    if used and cap and used >= 0 and cap > 0 and used < math.huge and cap < math.huge then
        return used, cap, used / cap * 100
    end
    return power(read(plate, "Watts", true))
end

local order = {}
function order.reserve(text)
    if text == "" then
        return 0
    end
    return amount(text)
end
function order.funds(cash, cost, reserve)
    if not cash or not cost or not reserve then
        return false, nil
    end
    local missing = cost + reserve - cash
    return missing <= 0, math.max(0, missing)
end
function order.reply(ok, accepted, payload, message)
    if not ok then
        return false, "Shop request failed: " .. tostring(accepted), "Network"
    end
    if accepted then
        return true, type(payload) == "table" and payload or nil
    end
    local code = type(payload) == "string" and payload or nil
    local text = type(message) == "string" and message ~= "" and message or code or "Order rejected"
    return false, text, code
end
function order.buyQty(remaining, price, cash, reserve, maxQty)
    if not remaining or not price or not cash or not reserve then
        return 0
    end
    if price <= 0 or maxQty < 1 or remaining < 1 then
        return 0
    end
    local affordable = math.floor((cash - reserve) / price)
    return math.max(0, math.min(math.floor(remaining), math.floor(maxQty), affordable))
end
function order.addQueue(entries, id, count, limit)
    count = math.floor(tonumber(count) or 0)
    if type(id) ~= "string" or id == "" or count < 1 then
        return false, "invalid"
    end
    limit = tonumber(limit) or 8
    for _, entry in ipairs(entries) do
        if entry.id == id then
            local previous = entry.remaining or 0
            entry.remaining = previous + count
            entry.total = (entry.total or previous) + count
            return true
        end
    end
    if #entries >= limit then
        return false, "limit"
    end
    entries[#entries + 1] = { id = id, remaining = count, total = count }
    return true
end
function order.encodeQueue(entries)
    local parts = {}
    for _, entry in ipairs(entries) do
        local remaining = math.floor(entry.remaining or 0)
        local total = math.max(remaining, math.floor(entry.total or remaining))
        if remaining > 0 and type(entry.id) == "string" then
            parts[#parts + 1] = entry.id .. ":" .. remaining .. ":" .. total
        end
    end
    return table.concat(parts, ",")
end
function order.decodeQueue(text, limit)
    local entries = {}
    if type(text) ~= "string" then
        return entries
    end
    limit = tonumber(limit) or 8
    for id, rawRemaining, rawTotal in text:gmatch("([^,:]+):(%d+):?(%d*)") do
        if #entries >= limit then
            break
        end
        local remaining = math.floor(tonumber(rawRemaining) or 0)
        local total = math.max(remaining, math.floor(tonumber(rawTotal) or remaining))
        if remaining > 0 then
            local found
            for _, entry in ipairs(entries) do
                if entry.id == id then
                    found = entry
                    break
                end
            end
            if found then
                found.remaining += remaining
                found.total += total
            else
                entries[#entries + 1] = { id = id, remaining = remaining, total = total }
            end
        end
    end
    return entries
end

function order.confirmed(accepted, result, id, qty)
    if accepted == false then
        return true
    end
    local count = type(result) == "table" and tonumber(result.Count)
    return accepted == true and count and count >= 1 and count <= qty and count % 1 == 0 and result.Id == id
end

function order.restoreQueue(flags, byId)
    local entries = order.decodeQueue(flags.QueueData, 8)
    for _, entry in ipairs(entries) do
        entry.item = byId[entry.id]
    end
    if flags.QueuePending then
        flags.AutoBuy = false
    end
    if flags.QueuePending or flags.AutoBuy == true or not entries[1] or not entries[1].item then
        flags.QueueEnabled = false
    end
    return entries
end

if not game then
    local field = {
        Visible = false,
        ContentText = "OFF: BREAKER",
        IsA = function(_, class)
            return class == "TextLabel" or class == "GuiObject"
        end,
    }
    local panel = {
        FindFirstChild = function()
            return field
        end,
    }
    assert(read(panel, "Throttled") == "" and read(panel, "Throttled", true) == field.ContentText)
    field.Visible = true
    assert(read(panel, "Throttled") == field.ContentText and read(nil, "Watts") == "")
    local watch = {}
    assert(breakerState(watch, 0, true, nil, 0) == "Idle")
    assert(breakerState(watch, 0, false, nil, 420) == "Active")
    assert(select(2, breakerState(watch, 1, false, "#2 OFF", nil)) == "off")
    assert(not select(2, breakerState(watch, 2, true, "#2 OFF", 420)))
    assert(breakerState(watch, 3, true, nil, 420) == "Checking")
    assert(breakerState(watch, 7, false, nil, 420) == "Unknown")
    assert(breakerState(watch, 8, true, nil, 420) == "Checking")
    assert(breakerState(watch, 11, true, nil, 0) == "No load")
    assert(select(2, breakerState(watch, 12, true, nil, 420)) == "clear")
    assert(not select(2, breakerState(watch, 13, true, nil, 420)))
    assert(gradeOf("Grade: S") == "S" and gradeOf("A Grade") == "A" and not gradeOf("PASSED MUMBLES"))
    local name, pct = runProgress("STUDY BUDDY 12.4%")
    assert(name == "STUDY BUDDY" and pct == 12.4 and not runProgress("Start the Gen 1 run"))
    local rate, eta, eff = runStats({ start = 0, score = 100, percent = 20, tf = 5 }, 60, 130, 40, 5)
    assert(rate == 30 and eta == 180 and eff == 6)
    assert(not runStats({ start = 0, score = 100, percent = 20, tf = 5 }, 60, 130, 40, 0))
    assert(trainingTimer("TEST IN", "5:44") == 344 and trainingTimer("TEST IN", "0:00") == 0)
    assert(not trainingTimer("RANK", "#24") and not trainingTimer("TEST IN", "1:99"))
    assert(total(200, 2, 300, 1) == 700 and total(200, 2, nil, 0) == 400 and not total(200, 2, nil, 1))
    assert(
        fits(500, 500, 300, 200, 100)
            and fits(500, 500, 299, 200, 100) == false
            and fits(nil, 500, 300, 200, 100) == nil
    )
    local samples = { { at = 0, cash = 150 }, { at = 5, cash = 180 } }
    assert(
        windowChange(samples, 65, 100, 1) == -80
            and not windowChange(samples, 59, 100, 1)
            and not windowChange(samples, 80, 100, 1)
    )
    assert(amount("$1,500.50") == 1500.5 and amount("1.5k") == 1500)
    assert(amount("0") == 0 and not amount("1,5") and not amount("1,,000") and not amount("--"))
    local used, cap, load = power("2,880 / 3,600 W")
    assert(used == 2880 and cap == 3600 and status(load, 80, 90) == "Warning")
    used, cap, load = power("95.0 / 144 kW")
    assert(used == 95000 and cap == 144000 and math.abs(load - 65.9722) < 0.01)
    used, cap = power("1.5 MW / 2 MW")
    assert(used == 1.5e6 and cap == 2e6)
    used, cap = power("95000 W / 144 kW")
    assert(used == 95000 and cap == 144000)
    used, cap = power("95 kW / 144 kW")
    assert(used == 95000 and cap == 144000)
    used, cap = power("0.5 GW / 1 GW")
    assert(used == 5e8 and cap == 1e9)
    assert(not power("0 / 0 W") and not power("loading") and not power("95 / 144"))
    field.ContentText = "95.0 / 144 kW"
    used, cap, load = powerReading(94980, 144000, panel)
    assert(used == 94980 and cap == 144000 and load == 94980 / 144000 * 100)
    used, cap = powerReading(0, 144000, panel)
    assert(used == 0 and cap == 144000)
    used, cap = powerReading(nil, 144000, panel)
    assert(used == 95000 and cap == 144000)
    used, cap = powerReading(94980, 0, panel)
    assert(used == 95000 and cap == 144000)
    used, cap = powerReading("94980", "144000", nil)
    assert(used == 94980 and cap == 144000)
    assert(status(90, 80, 90) == "Critical" and status(101, 80, 90) == "Over capacity")
    assert(estimate(150, 250, 50) == "00:02:00" and estimate(150, 250, -5) == "—")
    assert(maxUnits(1500, 100, 1200, 300, 100) == 3 and maxUnits(150, 100, 1200, 300, 0) == 1)
    assert(maxUnits(150, 100, 0, 0, 1) == 0 and not maxUnits(150, 0, 0, 0, 0))
    assert(order.reserve("") == 0 and order.reserve("1.5k") == 1500 and not order.reserve("oops"))
    local ok, missing = order.funds(1000, 400, 500)
    assert(ok and missing == 0)
    ok, missing = order.funds(1000, 400, 700)
    assert(not ok and missing == 100)
    assert(not order.funds(nil, 400, 0))
    local accepted, payload, code = order.reply(true, true, { Count = 2, Price = 200 }, nil)
    assert(accepted and payload.Count == 2)
    accepted, payload, code = order.reply(true, false, "Locked", "Unlocks later")
    assert(not accepted and payload == "Unlocks later" and code == "Locked")
    accepted, payload, code = order.reply(false, "boom")
    assert(not accepted and payload == "Shop request failed: boom" and code == "Network")
    local entries = {}
    assert(order.addQueue(entries, "GpuBudget", 2, 2) and #entries == 1)
    assert(order.addQueue(entries, "GpuBudget", 3, 2) and entries[1].remaining == 5 and entries[1].total == 5)
    assert(order.addQueue(entries, "NetLead", 1, 2) and #entries == 2)
    assert(not order.addQueue(entries, "Fan120", 1, 2))
    assert(not order.addQueue(entries, "NetLead", 0, 2))
    local encoded = order.encodeQueue(entries)
    assert(encoded == "GpuBudget:5:5,NetLead:1:1")
    local decoded = order.decodeQueue(encoded, 8)
    assert(#decoded == 2 and decoded[1].id == "GpuBudget" and decoded[1].remaining == 5 and decoded[1].total == 5)
    assert(#order.decodeQueue("GpuBudget:2,NetLead:4:6", 8) == 2)
    assert(#order.decodeQueue("bad", 8) == 0)
    local flags = { QueueData = encoded, QueueEnabled = true }
    local catalogue = { NetLead = {} }
    local restored = order.restoreQueue(flags, catalogue)
    assert(not flags.QueueEnabled and not restored[1].item and restored[2].item == catalogue.NetLead)
    assert(order.encodeQueue(restored) == encoded)
    catalogue.GpuBudget = {}
    flags.AutoBuy, flags.QueueEnabled = true, true
    order.restoreQueue(flags, catalogue)
    assert(flags.AutoBuy and not flags.QueueEnabled)
    flags.AutoBuy, flags.QueueEnabled = false, true
    order.restoreQueue(flags, catalogue)
    assert(flags.QueueEnabled)
    flags.QueuePending = "GpuBudget ×2"
    restored = order.restoreQueue(flags, catalogue)
    assert(not flags.QueueEnabled and order.encodeQueue(restored) == encoded)
    assert(not order.confirmed(nil, nil, "GpuBudget", 2))
    assert(not order.confirmed(true, { Id = "GpuBudget", Count = 0 }, "GpuBudget", 2))
    assert(not order.confirmed(true, { Id = "NetLead", Count = 2 }, "GpuBudget", 2))
    assert(order.confirmed(true, { Id = "GpuBudget", Count = 1 }, "GpuBudget", 2))
    assert(order.confirmed(false, "Locked", "GpuBudget", 2))
    flags.QueuePending, flags.QueueEnabled = nil, true
    flags.QueueData = ""
    assert(#order.restoreQueue(flags, catalogue) == 0 and not flags.QueueEnabled)
    assert(order.buyQty(5, 100, 350, 100, 10) == 2)
    assert(order.buyQty(4, 100, 1000, 0, 3) == 3)
    assert(order.buyQty(1, 100, 100, 100, 10) == 0)
    assert(order.buyQty(0, 100, 1000, 0, 3) == 0)
    return
end

local library = assert(getgenv().NSMW_GUI, "Load Build an AI through loader.luau")
local player = game:GetService("Players").LocalPlayer
local version = "1.7.0"
local running = true
local ui = library.new({
    title = "natsumiworld. · Build an AI",
    config_path = "NSMW_UI/buildanai.json",
    intro_duration = 0,
    on_unload = function()
        running = false
    end,
})
local main = ui:create_tab("Dashboard", "file:panels", "Main")
local training = ui:create_tab("AI Training", "file:bolt", "Main")
local hudTab = ui:create_tab("HUD", "file:visual", "Main")
local auto = ui:create_tab("Automation", "file:bolt", "Main")
local planner = ui:create_tab("Upgrades", "file:settings", "Main")
local compare = ui:create_tab("Shopping list", "file:panels", "Main")
local stats = ui:create_tab("Statistics", "file:panels", "Main")
local function label(group, title)
    return group:create_label({ title = title, text = "—" })
end
local function put(row, text)
    if row:get_text() ~= text then
        row:set_text(text)
    end
end
local function toggle(group, flag, title, default, callback)
    return group:create_toggle(flag, { title = title, default = default, keybind = false, callback = callback })
end
local function input(group, flag, title, placeholder)
    return group:create_textbox(flag, { title = title, placeholder = placeholder })
end
local function slider(group, flag, title, low, high, default, suffix)
    return group:create_slider(
        flag,
        { title = title, minimum = low, maximum = high, default = default, increment = 1, suffix = suffix }
    )
end
local function fmt(n, unit)
    if not n then
        return "—"
    end
    return string.format("%.2f", n):gsub("%.?0+$", "") .. (unit or "")
end
local function money(n)
    return n and "$" .. fmt(n) or "—"
end

local autoBuyTick
do
    local shopOptions, shopItems, shopById, shopMax = {}, {}, {}, 10
    local ok, economy = pcall(function()
        return require(game:GetService("ReplicatedStorage").Shared.Core.Economy)
    end)
    if ok and type(economy) == "table" then
        local okCatalogue, groups = pcall(economy.Catalogue)
        if okCatalogue and type(groups) == "table" then
            local seen = {}
            for _, group in ipairs(groups) do
                for _, item in ipairs(group.Items or {}) do
                    if item.Id and item.Name and type(item.Price) == "number" then
                        local option = item.Name .. " · " .. money(item.Price)
                        if seen[option] then
                            option ..= " (" .. item.Id .. ")"
                        end
                        seen[option] = true
                        table.insert(shopOptions, option)
                        shopItems[option] = item
                        shopById[item.Id] = item
                    end
                end
            end
        end
        local okMax, most = pcall(economy.MaxQuantity, player:GetAttribute("CratePremises"))
        if okMax and type(most) == "number" and most >= 1 then
            shopMax = math.floor(most)
        end
    end
    if #shopOptions == 0 then
        shopOptions = { "Catalogue unavailable" }
    end

    local function shopRemote()
        local replicated = game:GetService("ReplicatedStorage")
        local shared = replicated:FindFirstChild("Shared")
        local util = shared and shared:FindFirstChild("RBXUtil")
        local net = util and util:FindFirstChild("Net")
        return net and net:FindFirstChild("RF/ShopIntent") or nil
    end

    local queueOn
    local autoBusy, autoRetryAt, autoNotice, queueNotice = false, 0, nil, nil
    local autoHoldUntil, autoHoldCash, autoWasOn, queueWasOn = 0, nil, false, false
    local autoNotifyAt = 0
    local latestCash
    local flags = ui:load()
    local queue = order.restoreQueue(flags, shopById)
    local queueRemoveLookup = {}
    local addQueueSelection, removeQueueSelection, clearQueue

    local ordering = auto:create_group("Auto buy", "left")
    local autoBuy = toggle(ordering, "AutoBuy", "Auto order", false, function(on)
        if on and queueOn then
            queueOn:set_value(false, true)
        end
    end)
    local autoItem = ordering:create_dropdown(
        "AutoBuyItem",
        { title = "Component", options = shopOptions, default = shopOptions[1] }
    )
    local autoQty = slider(ordering, "AutoBuyQty", "Quantity", 1, shopMax, 1, "")
    local autoReserve = input(ordering, "AutoBuyReserve", "Cash reserve", "e.g. 1K")
    local autoNotify = toggle(ordering, "AutoBuyNotify", "Notify on order", true)
    local autoStatus = label(ordering, "Order status")
    put(autoStatus, "Off")

    local queueGroup = auto:create_group("Order queue", "left")
    queueOn = toggle(queueGroup, "QueueEnabled", "Run queue", false, function(on)
        if on then
            autoBuy:set_value(false, true)
        end
    end)
    local queueItem = queueGroup:create_dropdown(
        "QueueItem",
        { title = "Component", options = shopOptions, default = shopOptions[1] }
    )
    local queueCount = slider(queueGroup, "QueueTarget", "Target units", 1, 100, 1, "")
    queueGroup:create_button({
        title = "Add to queue",
        button_text = "Add",
        callback = function()
            return addQueueSelection ~= nil and addQueueSelection()
        end,
    })
    local queueRemove = queueGroup:create_dropdown(
        nil,
        { title = "Remove item", options = { "Queue is empty" }, default = "Queue is empty" }
    )
    queueGroup:create_button({
        title = "Remove selected",
        button_text = "Remove",
        callback = function()
            return removeQueueSelection ~= nil and removeQueueSelection()
        end,
    })
    queueGroup:create_button({
        title = "Clear queue",
        button_text = "Clear",
        callback = function()
            return clearQueue ~= nil and clearQueue()
        end,
    })
    local queueList = queueGroup:create_label({ title = "Queue", text = "Queue is empty." })
    local queueStatus = label(queueGroup, "Queue status")
    put(queueStatus, "Off")
    queueGroup:create_label({
        text = "Orders the top item first and waits for cash before moving to the next entry.",
    })

    local function setAutoStatus(text)
        put(autoStatus, text)
    end

    local function setQueueStatus(text)
        put(queueStatus, text)
    end

    local function refreshQueue(persist)
        local rows, options, lookup = {}, {}, {}
        for index, entry in ipairs(queue) do
            local name = entry.item and entry.item.Name or entry.id .. " (unavailable)"
            rows[#rows + 1] = string.format("%d. %s · %d/%d", index, name, entry.remaining, entry.total)
            local option = index .. ". " .. name
            options[#options + 1] = option
            lookup[option] = entry
        end
        queueRemoveLookup = lookup
        if #options == 0 then
            options = { "Queue is empty" }
        end
        queueRemove:set_options(options)
        put(queueList, #rows > 0 and table.concat(rows, "\n") or "Queue is empty.")
        if persist then
            flags.QueueData = order.encodeQueue(queue)
            if ui:get_autosave() then
                ui:save_now()
            end
        end
    end

    local function removeQueueEntry(entry, persist)
        entry.removed = true
        for index, queued in ipairs(queue) do
            if queued == entry then
                table.remove(queue, index)
                break
            end
        end
        refreshQueue(persist)
    end

    addQueueSelection = function()
        local item = shopItems[queueItem:get_value()]
        if not item then
            setQueueStatus("Select a shop component.")
            return false
        end
        local count = math.clamp(math.floor(queueCount:get_value()), 1, 100)
        local added, why = order.addQueue(queue, item.Id, count, 8)
        if not added then
            setQueueStatus(why == "limit" and "Queue is full (8 entries)." or "Invalid queue target.")
            return false
        end
        for _, entry in ipairs(queue) do
            if entry.id == item.Id then
                entry.item = item
                break
            end
        end
        refreshQueue(true)
        queueNotice = "Added · " .. item.Name .. " ×" .. count
        setQueueStatus(queueNotice)
        return true
    end

    removeQueueSelection = function()
        local entry = queueRemoveLookup[queueRemove:get_value()]
        if flags.QueuePending and autoBusy then
            setQueueStatus("Wait for the current order before removing items.")
            return false
        end
        if not entry or entry.removed then
            setQueueStatus("Queue is empty.")
            return false
        end
        local name = entry.item and entry.item.Name or entry.id
        if entry == queue[1] then
            flags.QueuePending = nil
        end
        removeQueueEntry(entry, true)
        if #queue == 0 and queueOn:get_value() then
            queueOn:set_value(false, true)
            queueNotice = "Queue empty"
        else
            queueNotice = "Removed · " .. name
        end
        setQueueStatus(queueNotice)
        return true
    end

    clearQueue = function()
        if flags.QueuePending and autoBusy then
            setQueueStatus("Wait for the current order before clearing the queue.")
            return false
        end
        flags.QueuePending = nil
        for _, entry in ipairs(queue) do
            entry.removed = true
        end
        table.clear(queue)
        refreshQueue(true)
        if queueOn:get_value() then
            queueOn:set_value(false, true)
        end
        queueNotice = "Queue cleared"
        setQueueStatus(queueNotice)
        return true
    end

    local function stopQueue(reason)
        queueWasOn = false
        queueNotice = "Stopped · " .. reason
        queueOn:set_value(false, true)
        setQueueStatus(queueNotice)
    end

    local function reviewPending()
        autoBuy:set_value(false, true)
        stopQueue(
            "Check purchases for "
                .. tostring(flags.QueuePending)
                .. ". Remove the first entry and re-add only missing units."
        )
    end

    refreshQueue(false)
    if flags.QueuePending then
        reviewPending()
    elseif queue[1] and not queue[1].item then
        stopQueue("Component unavailable: " .. queue[1].id)
    end

    local function queueIdleNotice()
        return queueNotice
            and (
                queueNotice:find("^Stopped · ")
                or queueNotice == "Queue complete"
                or queueNotice == "Queue cleared"
                or queueNotice == "Queue empty"
            )
    end

    local function launchOrder(kind, entry)
        local setStatus = kind == "queue" and setQueueStatus or setAutoStatus
        if autoBusy then
            if kind == "manual" then
                setAutoStatus("Order already in progress.")
            end
            return false
        end
        if flags.QueuePending then
            reviewPending()
            setStatus(queueNotice)
            return false
        end
        local item = if kind == "queue" then entry.item else shopItems[autoItem:get_value()]
        if not item then
            setStatus("Select a shop component.")
            return false
        end
        local reserve = order.reserve(autoReserve:get_value())
        if not reserve or reserve < 0 then
            setStatus("Invalid cash reserve.")
            return false
        end
        local cash = latestCash
        if not cash then
            setStatus("Waiting for the game HUD.")
            return false
        end
        local now = time()
        if now < autoHoldUntil and autoHoldCash then
            cash = math.min(cash, autoHoldCash)
        end
        local qty, cost
        if kind == "queue" then
            qty = order.buyQty(entry.remaining, item.Price, cash, reserve, shopMax)
            if qty < 1 then
                setStatus("Waiting for cash · need " .. money(math.max(0, item.Price + reserve - cash)) .. " more")
                return false
            end
            cost = item.Price * qty
        else
            qty = math.clamp(math.floor(autoQty:get_value()), 1, shopMax)
            cost = item.Price * qty
            local okFunds, missing = order.funds(cash, cost, reserve)
            if not okFunds then
                if kind == "auto" then
                    autoNotice = nil
                end
                setStatus("Waiting for cash · need " .. money(missing) .. " more")
                return false
            end
        end
        local remote = shopRemote()
        if not remote then
            setStatus("Shop remote unavailable.")
            return false
        end
        autoBusy = true
        if kind == "queue" then
            flags.QueuePending = item.Name .. " ×" .. qty
            flags.QueueData = order.encodeQueue(queue)
            if ui:get_autosave() and not ui:save_now() then
                flags.QueuePending = nil
                autoBusy = false
                stopQueue("Cannot save queue. No order sent.")
                return false
            end
            if not running then
                return false
            end
            queueNotice = nil
        else
            autoNotice = nil
        end
        setStatus("Ordering " .. item.Name .. " ×" .. qty .. "…")
        task.spawn(function()
            local okCall, accepted, payload, message = pcall(function()
                return remote:InvokeServer("Buy", item.Id, qty)
            end)
            local success, result, code = order.reply(okCall, accepted, payload, message)
            if not running then
                autoBusy = false
                return
            end
            autoBusy = false
            if kind == "queue" then
                if not okCall or not order.confirmed(accepted, result, item.Id, qty) then
                    reviewPending()
                    return
                end
                flags.QueuePending = nil
            end
            local doneAt = time()
            if success then
                local count = type(result) == "table" and tonumber(result.Count) or qty
                local paid = type(result) == "table" and tonumber(result.Price) or cost
                local text = "Ordered · " .. item.Name .. " ×" .. tostring(count) .. " · " .. money(paid)
                autoRetryAt = doneAt + 2
                autoHoldCash = math.max(0, cash - paid)
                autoHoldUntil = doneAt + 3
                if kind == "queue" then
                    if entry and not entry.removed then
                        entry.remaining = math.max(0, entry.remaining - count)
                        if entry.remaining <= 0 then
                            removeQueueEntry(entry, true)
                        else
                            refreshQueue(true)
                        end
                        if #queue == 0 then
                            queueNotice = "Queue complete"
                            setQueueStatus(queueNotice)
                            if queueOn:get_value() then
                                queueOn:set_value(false, true)
                            end
                            if autoNotify:get_value() then
                                ui:notify({ type = "success", title = "Auto buy", text = "Queue complete" })
                            end
                        else
                            queueNotice = text
                            setQueueStatus(text)
                            if autoNotify:get_value() and doneAt >= autoNotifyAt then
                                autoNotifyAt = doneAt + 15
                                ui:notify({
                                    type = "success",
                                    title = "Auto buy",
                                    text = item.Name .. " ×" .. tostring(count) .. " · " .. money(paid),
                                })
                            end
                        end
                    end
                else
                    autoNotice = text
                    setAutoStatus(text)
                    if autoNotify:get_value() and (kind == "manual" or doneAt >= autoNotifyAt) then
                        autoNotifyAt = doneAt + 15
                        ui:notify({
                            type = "success",
                            title = "Auto buy",
                            text = item.Name .. " ×" .. tostring(count) .. " · " .. money(paid),
                        })
                    end
                end
            else
                if kind == "queue" and entry.removed then
                    return
                end
                local fatal = code == "Locked" or code == "UnknownItem"
                local text = (fatal and "Stopped · " or "Order failed · ") .. tostring(result)
                autoRetryAt = doneAt + (code == "TooManyOrders" and 5 or 3)
                if kind == "queue" then
                    if fatal then
                        stopQueue(tostring(result))
                    else
                        queueNotice = text
                        setQueueStatus(text)
                    end
                    if ui:get_autosave() then
                        ui:save_now()
                    end
                else
                    autoNotice = text
                    setAutoStatus(text)
                    if fatal and kind == "auto" and autoBuy:get_value() then
                        autoBuy:set_value(false)
                    end
                end
                if autoNotify:get_value() and (fatal or kind == "manual" or doneAt >= autoNotifyAt) then
                    if not fatal and kind ~= "manual" then
                        autoNotifyAt = doneAt + 15
                    end
                    ui:notify({ type = "error", title = "Auto buy", text = tostring(result) })
                end
            end
        end)
        return true
    end

    ordering:create_button({
        title = "Order now",
        button_text = "Buy",
        callback = function()
            return launchOrder("manual")
        end,
    })
    ordering:create_label({
        text = "Places real shop orders without opening the monitor. Keeps the cash reserve; locked items show the unlock reason.",
    })

    autoBuyTick = function(cash, now)
        latestCash = cash
        local singleOn = autoBuy:get_value()
        local queueActive = queueOn:get_value()
        if flags.QueuePending and not autoBusy and (singleOn or queueActive) then
            reviewPending()
            return
        end
        if singleOn and queueActive then
            queueOn:set_value(false, true)
            queueActive = false
        end
        if singleOn then
            if queueWasOn then
                queueWasOn = false
                if not autoBusy and not queueIdleNotice() then
                    setQueueStatus("Off")
                end
            end
            if not autoWasOn then
                autoNotifyAt = 0
                autoRetryAt = 0
            end
            autoWasOn = true
            if autoBusy then
                return
            end
            local item = shopItems[autoItem:get_value()]
            if not item then
                setAutoStatus("Select a shop component.")
                return
            end
            local reserve = order.reserve(autoReserve:get_value())
            if not reserve or reserve < 0 then
                setAutoStatus("Invalid cash reserve.")
                return
            end
            if now < autoRetryAt then
                local text = autoNotice or "Waiting"
                setAutoStatus(text .. " · retry in " .. math.max(1, math.ceil(autoRetryAt - now)) .. "s")
                return
            end
            local effective = cash
            if cash and now < autoHoldUntil and autoHoldCash then
                effective = math.min(cash, autoHoldCash)
            end
            local qty = math.clamp(math.floor(autoQty:get_value()), 1, shopMax)
            local okFunds, missing = order.funds(effective, item.Price * qty, reserve)
            if not cash then
                setAutoStatus("Waiting for the game HUD.")
                return
            end
            if not okFunds then
                autoNotice = nil
                setAutoStatus("Waiting for cash · need " .. money(missing) .. " more")
                return
            end
            launchOrder("auto")
            return
        end
        if autoWasOn then
            autoWasOn = false
            if not autoBusy and not (autoNotice and autoNotice:find("^Stopped · ")) then
                setAutoStatus("Off")
            end
        end
        if queueActive then
            if not queueWasOn then
                autoNotifyAt = 0
                autoRetryAt = 0
            end
            queueWasOn = true
            if #queue == 0 then
                setQueueStatus("Queue is empty · add a component.")
                return
            end
            if autoBusy then
                return
            end
            local entry = queue[1]
            local item = entry and entry.item
            if not item then
                stopQueue("Component unavailable: " .. entry.id)
                return
            end
            local reserve = order.reserve(autoReserve:get_value())
            if not reserve or reserve < 0 then
                setQueueStatus("Invalid cash reserve.")
                return
            end
            if now < autoRetryAt then
                local text = queueNotice or "Waiting"
                setQueueStatus(text .. " · retry in " .. math.max(1, math.ceil(autoRetryAt - now)) .. "s")
                return
            end
            local effective = cash
            if cash and now < autoHoldUntil and autoHoldCash then
                effective = math.min(cash, autoHoldCash)
            end
            if not cash then
                setQueueStatus("Waiting for the game HUD.")
                return
            end
            local qty = order.buyQty(entry.remaining, item.Price, effective, reserve, shopMax)
            if qty < 1 then
                queueNotice = nil
                setQueueStatus(
                    "Waiting for cash · need " .. money(math.max(0, item.Price + reserve - effective)) .. " more"
                )
                return
            end
            launchOrder("queue", entry)
            return
        end
        if queueWasOn then
            queueWasOn = false
            if not autoBusy and not queueIdleNotice() then
                setQueueStatus("Off")
            end
        end
    end
end

local overview = main:create_group("Overview", "left")
local balance = label(overview, "Cash")
local compute = label(overview, "Compute")
local efficiency = label(overview, "Compute per watt")
local electricity = main:create_group("Power", "left")
local usage = label(electricity, "Load")
local remaining = label(electricity, "Available power")
local peak = label(electricity, "Peak load")
local session = main:create_group("Session", "right")
local elapsed = label(session, "Playtime")
local net = label(session, "Net cash change")
local rateLabel = label(session, "Average net change")
local gain = label(session, "Compute gained")
local start, cashStart, cashTime, tfStart, peakLoad
local activeRun, bestGrade, bestScore, runs, lastResult
local history, lastSample, peakCash, peakTF, peakWatts
local function reset()
    start, cashStart, cashTime, tfStart, peakLoad = time(), nil, nil, nil, nil
    history, lastSample, peakCash, peakTF, peakWatts = {}, -math.huge, nil, nil, nil
    activeRun, bestGrade, bestScore, runs, lastResult = nil, nil, nil, {}, nil
end
reset()
session:create_button({ title = "Session statistics", button_text = "Reset", callback = reset })
local source = main:create_group("Data source", "right")
local health = label(source, "Game HUD")
source:create_label({ text = "Power uses site attributes first, then the HUD. Purchases count toward net change." })

local run = training:create_group("Live training", "left")
local model = label(run, "Model / next step")
local smarts = label(run, "Smarts")
local timer = label(run, "Test countdown / rank")
local result = label(run, "Passed")
local room = training:create_group("Room and income", "right")
local temp = label(room, "Room temperature")
local heat = label(room, "Heat warning")
local income = label(room, "Displayed income")
local billRate = label(room, "Power bill")
local reminders = training:create_group("Automatic alerts", "left")
local testReminder = toggle(reminders, "TestReminder", "Upcoming test", true)
local lead = slider(reminders, "TestLead", "Remind before test", 10, 120, 30, "s")
local heatReminder = toggle(reminders, "HeatReminder", "Slowed by heat", true)
local passedReminder = toggle(reminders, "PassReminder", "New pass message", true)
local nextReminder = toggle(reminders, "NextReminder", "Next generation ready", true)
local metrics = training:create_group("Run estimates", "right")
local rateRow = label(metrics, "Smarts / min")
local efficiencyRow = label(metrics, "Smarts / min / TF")
local estimateRow = label(metrics, "Estimated time to 100%")
local log = training:create_group("Training history", "left")
local recordsRow = label(log, "Session best")
local runsRow = label(log, "Latest 5 of 50 observed runs")
local gradesRow = label(log, "Observed grades · newest first")
log:create_label({ text = "Only visible results count. Time starts when this tracker first sees a run." })
room:create_label({ text = "A dash means the game is not showing this indicator." })
local alerts = auto:create_group("Power monitor", "left")
local breakerMonitor = auto:create_group("Power protection", "right")
local breakerRow = label(breakerMonitor, "Circuit status")
local breakerAlert = toggle(breakerMonitor, "BreakerAlert", "Breaker OFF alert", true)
local recoveryAlert = toggle(breakerMonitor, "RecoveryAlert", "Power recovery alert", true)
breakerMonitor:create_label({
    text = "Active means power is in use. Only visible breaker warnings confirm a trip. Reset at the panel.",
})
local enabled = toggle(alerts, "PowerAlerts", "Power warnings", true)
local warning = slider(alerts, "Warning", "Warning", 50, 89, 80, "%")
local critical = slider(alerts, "Critical", "Critical", 90, 100, 90, "%")
local cooldown = slider(alerts, "Cooldown", "Alert cooldown", 5, 120, 30, "s")
local savings = auto:create_group("Savings goal", "right")
local goal
local target = savings:create_textbox("Goal", {
    title = "Target cash",
    placeholder = "e.g. 5K",
    callback = function(text)
        goal = amount(text)
    end,
})
goal = amount(target:get_value())
local goalAlert = toggle(savings, "GoalAlert", "Notify when reached", true)
local progress = label(savings, "Progress")
local eta = label(savings, "ETA at session average")
local display = main:create_group("Training HUD", "right")
local hud = ui:create_hud({
    name = "BuildAI",
    dock = "right",
    width = 254,
    height = 44,
    detail_height = 198,
    position_key = "BuildHUD",
})
local right = Enum.TextXAlignment.Right
ui:inline_icon(hud.head, "bolt", 18).Position = UDim2.fromOffset(11, 22)
hud:label(hud.head, "Build an AI", 35, 12, 96, 15, nil, true)
local statusLine = hud:label(hud.head, "", 131, 12, 79, 13, right, true)
local modelLine = hud:label(hud.detail, "", 14, 9, 164, 14, nil, true)
local percentLine = hud:label(hud.detail, "", 180, 9, 60, 12, right)
local progressBar = hud:meter(hud.detail, 14, 35, 226)
local scoreTitle = hud:label(hud.detail, "Smarts", 14, 46, 106, 12)
local scoreLine = hud:label(hud.detail, "", 14, 65, 106, 19, nil, true)
local clockTitle = hud:label(hud.detail, "", 122, 46, 118, 12, right)
local clockLine = hud:label(hud.detail, "", 122, 65, 118, 19, right, true)
local function metric(title)
    return {
        label = hud:label(hud.detail, title, 14, 0, 99, 13),
        value = hud:label(hud.detail, "", 115, 0, 125, 13, right, true),
    }
end
local cashLine, tfLine, netLine = metric("Cash"), metric("Compute"), metric("Net/min")
local extraLine, etaLine = metric("Smarts/min"), metric("Training ETA")
local roomLine, sessionLine, powerLine = metric("Room"), metric("Session"), metric("Power")
local circuitLine = metric("Circuit")
local meter = hud:meter(hud.detail, 14, 181, 226)
local show = display:create_toggle("TrainingHUD", {
    title = "Show training HUD",
    default = true,
    keybind = false,
    callback = function(on)
        hud:set_visible(on)
    end,
})
hud:set_visible(show:get_value())
display:create_keybind("TrainingHUDKey", {
    title = "Show / hide HUD",
    default = "H",
    callback = function()
        show:set_value(not show:get_value())
    end,
})
display:create_button({
    title = "HUD position",
    button_text = "Reset",
    callback = function()
        hud:reset()
    end,
})
local appearance = hudTab:create_group("Appearance", "left")
local mode = appearance:create_dropdown(
    "HUDMode",
    { title = "Layout", options = { "Minimal", "Compact", "Detailed" }, default = "Compact" }
)
local zoom = slider(appearance, "HUDZoom", "Scale", 65, 150, 100, "%")
local opacity = slider(appearance, "HUDOpacity", "Opacity", 20, 100, 95, "%")
local colors = ui:accent_names()
table.insert(colors, 1, "Theme")
local accent = appearance:create_dropdown("HUDAccent", { title = "Accent", options = colors, default = "Theme" })
local lock = toggle(appearance, "HUDLock", "Lock position", false)
appearance:create_label({ text = "Show / hide and shortcut: Dashboard > Training HUD. Drag the header to move." })
local fields = hudTab:create_group("Visible metrics", "right")
local showScore = toggle(fields, "HUDScore", "Smarts", true)
local showCash = toggle(fields, "HUDCash", "Cash", true)
local showCompute = toggle(fields, "HUDCompute", "Compute and net/min", true)
local showPower = toggle(fields, "HUDPower", "Power", true)
local showExtra = toggle(fields, "HUDExtra", "Detailed: estimates", true)
local showRoom = toggle(fields, "HUDRoom", "Detailed: temperature", true)
local layoutControls =
    { mode, zoom, opacity, accent, lock, showScore, showCash, showCompute, showPower, showExtra, showRoom }
local lastLayout = {}
local function layoutHud()
    local changed = false
    for _, control in ipairs(layoutControls) do
        local value = control:get_value()
        if lastLayout[control] ~= value then
            lastLayout[control] = value
            changed = true
        end
    end
    if not changed then
        return
    end
    local style = mode:get_value()
    local minimal, detailed = style == "Minimal", style == "Detailed"
    local withScore = showScore:get_value()
    scoreTitle.Visible, scoreLine.Visible = not minimal and withScore, not minimal and withScore
    clockTitle.Visible, clockLine.Visible = not minimal, not minimal
    for _, row in ipairs({ clockTitle, clockLine }) do
        row.Position = UDim2.fromOffset(withScore and 122 or 14, row.Position.Y.Offset)
        row.Size = UDim2.fromOffset(withScore and 118 or 226, 20)
        row.TextXAlignment = withScore and right or Enum.TextXAlignment.Left
    end
    local y = minimal and 45 or 94
    local function place(row, on)
        local visible = not minimal and on
        row.label.Visible, row.value.Visible = visible, visible
        if visible then
            row.label.Position = UDim2.fromOffset(14, y)
            row.value.Position = UDim2.fromOffset(115, y)
            y += 21
        end
    end
    place(cashLine, showCash:get_value())
    place(tfLine, showCompute:get_value())
    place(netLine, showCompute:get_value())
    place(extraLine, detailed and showExtra:get_value())
    place(etaLine, detailed and showExtra:get_value())
    place(roomLine, detailed and showRoom:get_value())
    place(sessionLine, detailed)
    place(circuitLine, showPower:get_value())
    place(powerLine, showPower:get_value())
    meter(0, y + 3, powerLine.value.Visible)
    hud:configure({
        width = 254,
        height = 44,
        detail_height = y + (powerLine.value.Visible and 19 or 6),
        zoom = zoom:get_value() / 100,
        opacity = opacity:get_value() / 100,
        locked = lock:get_value(),
        accent = ui:accent_color(accent:get_value()),
    })
end

local parts = planner:create_group("Component · manual input", "left")
local price = input(parts, "Price", "Unit price", "e.g. 500")
local watts = input(parts, "Watts", "Watts per unit", "e.g. 200")
local perf = input(parts, "Compute", "TF per unit", "e.g. 50")
local qty = slider(parts, "Quantity", "Quantity", 1, 100, 1, "")
local reserve = input(parts, "Reserve", "Reserve (W)", "0")
local cart = planner:create_group("Shopping list", "right")
local cost = label(cart, "Total cost")
local budget = label(cart, "Cash after purchase")
local maxQty = label(cart, "Max units within cash and power limits")
local projected = planner:create_group("Projected totals", "right")
local futureTF = label(projected, "Compute")
local futurePower = label(projected, "Power load")
local advice = label(projected, "Recommendation")
local value = label(parts, "Component efficiency")
parts:create_button({
    title = "Component inputs",
    button_text = "Clear",
    callback = function()
        price:clear()
        watts:clear()
        perf:clear()
        reserve:clear()
        qty:set_value(1)
    end,
})
local second = compare:create_group("Component B", "left")
second:create_label({ text = "Component A uses your Upgrades inputs. Enter B to compare or plan a combined purchase." })
local priceB = input(second, "PriceB", "Unit price", "e.g. 750")
local wattsB = input(second, "WattsB", "Watts per unit", "e.g. 300")
local perfB = input(second, "ComputeB", "TF per unit", "e.g. 85")
local qtyB = slider(second, "QuantityB", "Quantity", 0, 100, 0, "")
local ranking = compare:create_group("Per unit", "right")
local bestValue = label(ranking, "Compute per dollar")
local bestPower = label(ranking, "Compute per watt")
local combined = compare:create_group("A + B", "right")
local bill = label(combined, "Purchase cost")
local projection = label(combined, "Projected compute and load")
local check = label(combined, "Budget and power reserve")
local shopping = auto:create_group("Shopping list", "right")
local affordable = toggle(shopping, "Affordable", "Notify when plan fits", false)
shopping:create_label({ text = "Alerts when cash and power meet the plan after a shortfall. No automatic purchases." })
local records = stats:create_group("Session peaks", "left")
local highCash = label(records, "Highest balance")
local highTF = label(records, "Highest compute")
local highWatts = label(records, "Highest consumption")
local trends = stats:create_group("Net cash change", "right")
local windows = { 1, 5, 15, 60 }
local changes = {}
for _, minutes in ipairs(windows) do
    changes[minutes] = label(trends, "Last " .. minutes .. " min")
end
trends:create_label({ text = "Sampled every 5 seconds. A dash means the full time window is unavailable." })
local recent = stats:create_group("Recent history", "left")
local timeline = label(recent, "Session time · Cash · Compute · Load")
ui:create_settings({
    version = version,
    description = "Build an AI · local HUD monitoring and upgrade planning",
    reset_hud = function()
        hud:reset()
    end,
})

local gradeRank = { S = 6, A = 5, B = 4, C = 3, D = 2, F = 1 }
local function trackRun(line, title, clock, pass, score, tf)
    local now = time()
    local name, pct = runProgress(line)
    if score then
        bestScore = math.max(bestScore or 0, score)
    end
    if name and (not activeRun or activeRun.name ~= name or pct < activeRun.latest) then
        activeRun = { name = name, start = now, score = score, tf = tf, percent = pct, latest = pct }
        table.insert(runs, 1, activeRun)
        if #runs > 50 then
            table.remove(runs)
        end
    end
    local rate, eta, eff
    if activeRun then
        if name then
            activeRun.latest = pct
            if tf ~= activeRun.tf or title == "NO MACHINE ON" then
                activeRun.start, activeRun.tf, activeRun.score, activeRun.percent = now, tf, score, pct
            end
            if title ~= "NO MACHINE ON" then
                rate, eta, eff = runStats(activeRun, now, score, pct, tf)
            end
        end
        local grade = gradeOf(line .. " " .. pass .. " " .. title .. " " .. clock)
        if title == "GRADE" and gradeRank[clock] then
            grade = clock
        end
        if grade then
            activeRun.grade = grade
            if not bestGrade or gradeRank[grade] > gradeRank[bestGrade] then
                bestGrade = grade
            end
        end
        local message = pass ~= "" and pass or line:match("^FAILED.*") or line:match("^PASSED.*")
        if message and (not name or message:upper():find(name:upper(), 1, true)) then
            activeRun.result = message
        end
        local resultText = activeRun.result or (grade and "Grade " .. grade)
        if resultText and activeRun.notified ~= resultText then
            activeRun.notified, lastResult = resultText, resultText
            if passedReminder:get_value() then
                ui:notify({ type = "info", text = resultText })
            end
        end
        if line:match("^Start the Gen") and not activeRun.ready then
            activeRun.ready = true
            if nextReminder:get_value() then
                ui:notify({ type = "info", text = line })
            end
        end
    end
    local lines, grades = {}, {}
    for i, entry in ipairs(runs) do
        if i <= 5 then
            table.insert(
                lines,
                entry.name .. " · " .. fmt(entry.latest, "%") .. (entry.result and " · " .. entry.result or "")
            )
        end
        if entry.grade then
            table.insert(grades, entry.name .. ": " .. entry.grade)
        end
    end
    put(runsRow, #lines > 0 and table.concat(lines, "\n") or "Waiting for training")
    put(gradesRow, #grades > 0 and table.concat(grades, " · ") or "No grade observed")
    put(recordsRow, fmt(bestScore, " smarts") .. " · Grade " .. (bestGrade or "—"))
    put(rateRow, fmt(rate))
    put(efficiencyRow, fmt(eff))
    put(estimateRow, eta and duration(eta) or "—")
    extraLine.value.Text = fmt(rate)
    etaLine.value.Text = eta and duration(eta) or "—"
    sessionLine.value.Text = duration(now - start)
    return pct, name
end

local runFlags = { reminded = false, slowed = false }
local function updateTraining(root, cluster, plate, tf, breakerOff)
    local gen = root and root:FindFirstChild("Gen")
    local rate = cluster and cluster:FindFirstChild("Rate")
    local title, clock = read(gen, "Kick"), read(gen, "Clock")
    local left = trainingTimer(title, clock)
    local line, score = read(gen, "Line"), read(gen, "Smarts")
    local pass = read(gen and gen:FindFirstChild("PassedRow"), "Passed")
    local slow = read(rate, "Slowed")
    layoutHud()
    local percent, name = trackRun(line, title, clock, pass, amount(score), tf)
    local paused = title == "NO MACHINE ON" or tf == 0 and percent ~= nil
    local phase = paused and "Offline"
        or slow ~= "" and "Heat"
        or title == "THE TEST" and "Testing"
        or percent == 100 and "Complete"
        or percent and "Training"
        or title == "RANK" and "Ready"
        or "Waiting"
    if breakerOff then
        hud:status(statusLine, "Breaker", "error")
    else
        hud:status(
            statusLine,
            phase,
            (paused or slow ~= "") and "warning" or phase == "Complete" and "success" or "info"
        )
    end
    modelLine.Text = name or (line ~= "" and line or "Waiting for training")
    percentLine.Text = fmt(percent, "%")
    scoreLine.Text = score ~= "" and score or "—"
    local timing = title .. (clock ~= "" and " " .. clock or "")
    clockTitle.Text = title == "TEST IN" and "Test in"
        or title == "THE TEST" and "Test remaining"
        or title == "RANK" and "Rank"
        or title
    clockLine.Text = clock ~= "" and clock or "—"
    progressBar((percent or 0) / 100)
    local function showValue(row, value)
        put(row, value ~= "" and value or "—")
    end
    showValue(model, line)
    showValue(smarts, score)
    showValue(timer, timing)
    showValue(result, pass ~= "" and pass or lastResult or "")
    showValue(temp, read(plate and plate:FindFirstChild("Room"), "RoomTemp"))
    roomLine.value.Text = temp:get_text()
    showValue(heat, slow)
    showValue(income, read(rate, "Income"))
    showValue(billRate, read(rate, "Bill"))
    if left and left > lead:get_value() or title == "RANK" then
        runFlags.reminded = false
    end
    if left and left <= lead:get_value() and not runFlags.reminded and testReminder:get_value() then
        runFlags.reminded = true
        ui:notify({ type = "info", text = "AI test in " .. clock })
    end
    if slow ~= "" and not runFlags.slowed and heatReminder:get_value() then
        ui:notify({ type = "warning", text = "Training: " .. slow })
    end
    runFlags.slowed = slow ~= ""
end

local breakerWatch = {}
local function monitorBreaker(root, plate, used)
    local off
    local alertsFrame = root and root:FindFirstChild("Alerts")
    local ids = {}
    if alertsFrame then
        for _, alert in ipairs(alertsFrame:GetChildren()) do
            local title = read(alert:FindFirstChild("Body"), "Title"):upper()
            local id = title:match("BREAKER%s+(%d+)%s+IS OFF")
            if id then
                table.insert(ids, "#" .. id)
            end
        end
    end
    if #ids > 0 then
        table.sort(ids)
        off = table.concat(ids, ", ") .. " OFF"
    elseif read(plate, "Throttled"):upper():find("OFF: BREAKER", 1, true) then
        off = "Breaker OFF"
    end
    local hudVisible = breakerWatch.off and not off and read(plate, "Watts") ~= ""
    local state, event = breakerState(breakerWatch, time(), hudVisible, off, used)
    put(breakerRow, state)
    hud:status(circuitLine.value, state, off and "error" or state == "Active" and "success" or "warning")
    if event == "off" and breakerAlert:get_value() then
        ui:notify({ type = "error", title = "Breaker warning", text = off .. " · Reset at the breaker panel." })
    elseif event == "clear" and recoveryAlert:get_value() then
        ui:notify({ type = "success", text = "Breaker warning cleared. Power draw detected." })
    end
    return off ~= nil
end

local function sample()
    local cluster = player:FindFirstChildOfClass("PlayerGui")
    for _, name in ipairs({ "HudRig", "Root", "Cluster" }) do
        cluster = cluster and cluster:FindFirstChild(name)
    end
    local plate = cluster and cluster:FindFirstChild("Plate")
    local root = cluster and cluster.Parent
    local cash = amount(read(cluster, "Cash", true))
    local tf = amount((read(plate, "Compute", true):gsub("%s*TF%s*$", "")))
    local used, cap, load = powerReading(player:GetAttribute("SiteWatts"), player:GetAttribute("SiteCapacity"), plate)
    local breakerOff = monitorBreaker(root, plate, used)
    updateTraining(root, cluster, plate, tf, breakerOff)
    return cash, tf, used, cap, load
end

local function statistics(now, cash, tf, used, load)
    if cash then
        peakCash = math.max(peakCash or 0, cash)
    end
    if tf then
        peakTF = math.max(peakTF or 0, tf)
    end
    if used then
        peakWatts = math.max(peakWatts or 0, used)
    end
    put(highCash, money(peakCash))
    put(highTF, fmt(peakTF, " TF"))
    put(highWatts, fmt(peakWatts, " W"))
    if now - lastSample < 5 then
        return
    end
    lastSample = now
    table.insert(history, {
        at = now,
        cash = cash,
        summary = duration(now - start) .. " · " .. money(cash) .. " · " .. fmt(tf, " TF") .. " · " .. fmt(
            load,
            "%"
        ),
    })
    if #history > 721 then
        table.remove(history, 1)
    end
    for _, minutes in ipairs(windows) do
        put(changes[minutes], money(windowChange(history, now, cash, minutes)))
    end
    local lines = {}
    for i = #history, math.max(1, #history - 5), -1 do
        table.insert(lines, history[i].summary)
    end
    put(timeline, table.concat(lines, "\n"))
end

local function compareRatio(a, x, b, y)
    if not a or not b or not x or not y or x == 0 or y == 0 then
        return "—"
    end
    local first, secondRatio = a / x, b / y
    local winner = first == secondRatio and "Tie" or first > secondRatio and "A wins" or "B wins"
    return string.format("A %.4g · B %.4g · %s", first, secondRatio, winner)
end

local planState = {}
local function shoppingList(cash, tf, used, cap, p, w, t, count, keep, warnAt, critAt)
    local b, draw, speed, extra =
        amount(priceB:get_value()), amount(wattsB:get_value()), amount(perfB:get_value()), qtyB:get_value()
    put(bestValue, compareRatio(t, p, speed, b))
    put(bestPower, compareRatio(t, w, speed, draw))
    local costAll = total(p, count, b, extra)
    local powerAll = total(w, count, draw, extra)
    local gainAll = total(t, count, speed, extra)
    local load = cap and powerAll and (used + powerAll) / cap * 100
    put(bill, "A × " .. count .. " + B × " .. extra .. " · " .. money(costAll))
    put(
        projection,
        fmt(tf and gainAll and tf + gainAll, " TF") .. " · " .. fmt(load, "% · ") .. status(load, warnAt, critAt)
    )
    local free = cap and cap - used
    local ready = fits(cash, costAll, free, powerAll, keep)
    if ready == nil then
        put(check, "Waiting for prices, watts, reserve or game HUD.")
        return
    end
    put(
        check,
        ready and "Fits · " .. money(cash - costAll) .. " left · " .. fmt(free - powerAll - keep, " W above reserve")
            or "Shortfall: "
                .. money(math.max(0, costAll - cash))
                .. " · "
                .. fmt(math.max(0, powerAll + keep - free), " W")
    )
    local plan = table.concat({ costAll, powerAll, keep }, ":")
    if affordable:get_value() and planState.plan == plan and planState.ready == false and ready then
        ui:notify({ type = "success", text = "Shopping list fits your budget and power reserve." })
    end
    planState.plan, planState.ready = plan, ready
end

local alert = { lastAlert = -math.huge, level = 0, reached = nil }
local function update()
    local cash, tf, used, cap, load = sample()
    local now = time()
    statistics(now, cash, tf, used, load)
    if cash and not cashStart then
        cashStart, cashTime = cash, now
    end
    if tf and not tfStart then
        tfStart = tf
    end
    if load then
        peakLoad = math.max(peakLoad or 0, load)
    end
    local diff = cash and cash - cashStart
    local rate = diff and now - cashTime >= 5 and diff * 60 / (now - cashTime) or nil
    local warnAt, critAt = warning:get_value(), critical:get_value()
    local state = status(load, warnAt, critAt)
    put(balance, money(cash))
    put(compute, fmt(tf, " TF"))
    put(efficiency, fmt(tf and used and used > 0 and tf / used or nil, " TF/W"))
    put(usage, load and fmt(used) .. " / " .. fmt(cap, " W · ") .. fmt(load, "% · ") .. state or "Waiting")
    put(remaining, fmt(cap and cap - used, " W"))
    put(peak, fmt(peakLoad, "%"))
    put(elapsed, duration(now - start))
    put(net, money(diff))
    put(rateLabel, rate and money(rate) .. "/min · " .. money(rate * 60) .. "/h" or "—")
    put(gain, fmt(tf and tf - tfStart, " TF"))
    put(
        health,
        cash and tf and load and "Connected"
            or "Waiting for " .. (not cash and "cash" or not tf and "compute" or "power")
    )
    cashLine.value.Text = money(cash)
    tfLine.value.Text = fmt(tf, " TF")
    hud:status(
        netLine.value,
        rate and (rate < 0 and "−" or rate > 0 and "+" or "") .. money(math.abs(rate)) or "—",
        rate and rate < 0 and "warning" or rate and rate > 0 and "success" or "info"
    )
    hud:status(
        powerLine.value,
        fmt(load, "%"),
        load and load >= critAt and "error" or load and load >= warnAt and "warning" or "info"
    )
    meter((load or 0) / 100)
    if load then
        local nextLevel = load >= critAt and 2 or load >= warnAt and 1 or 0
        alert.level = enabled:get_value() and math.min(alert.level, nextLevel) or 0
        if
            enabled:get_value()
            and nextLevel > alert.level
            and (now - alert.lastAlert >= cooldown:get_value() or nextLevel == 2 and alert.level == 1)
        then
            ui:notify({
                type = nextLevel == 2 and "error" or "warning",
                text = "Power: " .. fmt(load, "% · ") .. state,
            })
            alert.level, alert.lastAlert = nextLevel, now
        end
    end
    if goal ~= alert.reached then
        alert.reached = nil
    end
    put(
        progress,
        goal and goal > 0 and cash and fmt(cash / goal * 100, "% · ") .. money(math.max(0, goal - cash)) .. " left"
            or "Enter a positive target and wait for cash"
    )
    put(eta, estimate(cash, goal, rate))
    if goal and goal > 0 and cash and cash >= goal and not alert.reached then
        alert.reached = goal
        if goalAlert:get_value() then
            ui:notify({ type = "success", text = "Savings goal reached: " .. money(goal) })
        end
    end

    local p, w, t, count =
        amount(price:get_value()), amount(watts:get_value()), amount(perf:get_value()), qty:get_value()
    local keep = reserve:get_value() == "" and 0 or amount(reserve:get_value())
    shoppingList(cash, tf, used, cap, p, w, t, count, keep, warnAt, critAt)
    local total = p and p * count
    local nextLoad = w and cap and (used + w * count) / cap * 100
    local limit = maxUnits(cash, p, cap and cap - used, w, keep)
    put(cost, money(total))
    put(budget, money(cash and total and cash - total))
    put(maxQty, fmt(limit))
    put(futureTF, fmt(tf and t and tf + t * count, " TF"))
    put(futurePower, nextLoad and fmt(nextLoad, "% · ") .. status(nextLoad, warnAt, critAt) or "—")
    put(
        value,
        fmt(t and w and w > 0 and t / w or nil, " TF/W") .. " · " .. fmt(t and p and p > 0 and t / p or nil, " TF/$")
    )
    put(
        advice,
        not limit and "Need cash, power, positive price and valid watts."
            or cash < total and "Save another " .. money(total - cash)
            or count > limit and "Reduce quantity or increase power capacity."
            or nextLoad >= warnAt and "Fits, but projected load is high."
            or "Within budget and power reserve."
    )
    autoBuyTick(cash, now)
end
update()
task.spawn(function()
    while running do
        task.wait(1)
        if running then
            update()
        end
    end
end)
return {
    version = version,
    unload = function()
        if running then
            running = false
            ui:unload()
        end
    end,
}
