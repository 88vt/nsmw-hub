-- Standalone check: luau games/buildanai.luau
local factors = { [""] = 1, K = 1e3, M = 1e6, B = 1e9, T = 1e12 }
local function finite(n)
    return type(n) == "number" and n > -math.huge and n < math.huge
end
local function amount(text)
    if type(text) ~= "string" then
        return
    end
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
    if finite(used) and finite(cap) and cap > 0 and finite(used / cap * 100) then
        return used, cap, used / cap * 100
    end
end

local function maxUnits(cash, price, available, watts, reserve, cashReserve)
    cashReserve = cashReserve == nil and 0 or cashReserve
    if
        not finite(cash)
        or not finite(price)
        or price <= 0
        or not finite(available)
        or not finite(watts)
        or watts < 0
        or not finite(reserve)
        or reserve < 0
        or not finite(cashReserve)
        or cashReserve < 0
    then
        return
    end
    if available < reserve or cash < cashReserve then
        return 0
    end
    local count = math.min((cash - cashReserve) / price, watts > 0 and (available - reserve) / watts or math.huge)
    return finite(count) and math.floor(count) or nil
end

local function status(load, warning, critical)
    if not finite(load) then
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
    if not finite(seconds) or seconds < 0 then
        return "—"
    end
    local s = math.floor(seconds)
    return string.format("%02.0f:%02d:%02d", s // 3600, s // 60 % 60, s % 60)
end

local function estimate(cash, target, rate)
    if not finite(cash) or not finite(target) or target <= 0 then
        return "—"
    end
    if cash >= target then
        return "Reached"
    end
    if not finite(rate) or rate <= 0 then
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
    local result = a * count + (b or 0) * extra
    return finite(result) and result or nil
end

local function fits(cash, cost, free, draw, reserve, cashReserve)
    cashReserve = cashReserve == nil and 0 or cashReserve
    if
        not finite(cash)
        or not finite(cost)
        or not finite(free)
        or not finite(draw)
        or not finite(reserve)
        or not finite(cashReserve)
        or cost < 0
        or draw < 0
        or reserve < 0
        or cashReserve < 0
    then
        return nil
    end
    return cash - cashReserve >= cost and free - reserve >= draw
end

local function trainingTimer(title, clock)
    if title ~= "TEST IN" or type(clock) ~= "string" then
        return nil
    end
    local minutes, seconds = clock:match("^%s*(%d+):(%d%d)%s*$")
    local m, s = tonumber(minutes), tonumber(seconds)
    if finite(m) and s and s < 60 and finite(m * 60 + s) then
        return m * 60 + s
    end
end

local function gradeOf(text)
    local upper = text:upper()
    return upper:match("%f[%a]GRADE%s*[:%-]?%s*([SABCDF])%f[%A]") or upper:match("%f[%a]([SABCDF])%s+GRADE%f[%A]")
end

local function runProgress(line)
    if type(line) ~= "string" then
        return
    end
    local name, pct = line:match("^%s*(%S.-)%s+([%d.]+)%%%s*$")
    local value = tonumber(pct)
    if value and value <= 100 then
        return name, value
    end
end

local function runStats(run, now, score, percent, tf)
    if not finite(tf) or tf <= 0 or tf ~= run.tf then
        return nil, nil, nil
    end
    local seconds = now - run.start
    if seconds < 5 then
        return nil, nil, nil
    end
    local rate = score and run.score and (score - run.score) * 60 / seconds or nil
    local delta = percent - run.percent
    local eta = percent == 100 and 0 or delta > 0 and math.ceil((100 - percent) * seconds / delta) or nil
    local efficiency = rate and rate / tf or nil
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
    if finite(used) and finite(cap) and used >= 0 and cap > 0 and finite(used / cap * 100) then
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

local build = {}
local function whole(text, low, high)
    local n = amount(text)
    if n and n % 1 == 0 and n >= low and n <= high then
        return n
    end
end

local function bayPlan(rows, columns, occupied)
    if not rows or not columns or type(occupied) ~= "string" then
        return nil
    end
    local taken = {}
    for token in occupied:upper():gmatch("[^,%s]+") do
        local row, column = token:match("^([A-Z])(%d+)$")
        column = tonumber(column)
        if not row or not column or row:byte() - 64 > rows or column < 1 or column > columns then
            return nil
        end
        taken[row .. column] = true
    end
    local free = {}
    for row = 1, rows do
        for column = 1, columns do
            local name = string.char(64 + row) .. column
            if not taken[name] then
                free[#free + 1] = name
            end
        end
    end
    return free
end

local function stockPlan(nodes, text)
    if not nodes or type(text) ~= "string" or text:match("^%s*$") then
        return nil
    end
    local missing, seen = {}, {}
    local complete = nodes
    for entry in (text .. ","):gmatch("(.-),") do
        local name, perNode, stock = entry:match("^%s*([^:]+)%s*:%s*(%d+)%s*:%s*(%d+)%s*$")
        name = name and name:match("^%s*(.-)%s*$")
        perNode, stock = whole(perNode, 1, 1000), whole(stock, 0, 1000000)
        if not name or name == "" or not perNode or not stock or seen[name:lower()] then
            return nil
        end
        seen[name:lower()] = true
        complete = math.min(complete, math.floor(stock / perNode))
        local shortage = nodes * perNode - stock
        if shortage > 0 then
            missing[#missing + 1] = name .. " ×" .. shortage
        end
    end
    return complete, missing
end

function build.kindFits(partDef, socket, fits)
    if type(partDef) ~= "table" or type(socket) ~= "table" then
        return false
    end
    if partDef.Kind ~= socket.Kind then
        return false
    end
    if type(fits) == "function" then
        return fits(partDef, socket) == true
    end
    if partDef.Form == socket.Form then
        return true
    end
    return type(socket.Fits) == "table" and table.find(socket.Fits, partDef.Form) ~= nil
end
function build.pickStock(socket, stock, fits)
    if type(socket) ~= "table" then
        return nil
    end
    for _, candidate in ipairs(stock or {}) do
        if build.kindFits(candidate.def, socket, fits) then
            return candidate
        end
    end
end
function build.rackFreeRail(occupied, rails)
    for rail = 1, math.floor(tonumber(rails) or 0) do
        if not (occupied and occupied[rail]) then
            return rail
        end
    end
end
function build.rackAccepts(nodeDef, rackDef, bolted)
    if bolted ~= true or type(nodeDef) ~= "table" or type(rackDef) ~= "table" then
        return false
    end
    if nodeDef.Kind ~= "Case" or nodeDef.Form ~= "Server" or rackDef.Kind ~= "Rack" then
        return false
    end
    if nodeDef.Liquid and rackDef.Liquid ~= true then
        return false
    end
    return true
end
function build.nodeBuilt(sockets)
    for _, socket in ipairs(sockets or {}) do
        if socket.Kind == "Motherboard" then
            return socket.Part ~= nil
        end
    end
    return false
end
function build.restY(surfaceY, height)
    if type(surfaceY) ~= "number" or type(height) ~= "number" then
        return nil
    end
    return surfaceY + height / 2
end
function build.portCandidates(port)
    local list = { port }
    if type(port) ~= "string" then
        return {}
    end
    if port:match("^Net%d+$") or port:match("^Up%d+$") then
        list[#list + 1] = "Switch/" .. port
    elseif port == "CoolIn" then
        list[#list + 1] = "Manifold/CoolIn"
    elseif port:match("^Pdu%d+$") or port == "PduIn" then
        list[#list + 1] = "Pdu/" .. port
    end
    return list
end
function build.requiredEmpty(socket)
    return type(socket) == "table" and socket.Part == nil and (socket.Need == true or socket.Kind == "Motherboard")
end
function build.freeBay(bays, used)
    for _, bay in ipairs(bays or {}) do
        if not (used and used[bay]) then
            return bay
        end
    end
    return nil
end
function build.bayFitY(floorY, height)
    if type(floorY) ~= "number" or type(height) ~= "number" then
        return nil
    end
    return floorY + height / 2
end
function build.leadDeficit(needed, stock)
    return math.max(0, math.floor(tonumber(needed) or 0) - math.max(0, math.floor(tonumber(stock) or 0)))
end
function build.flattenableBox(info)
    if type(info) ~= "table" or info.Kind ~= "Box" or info.Flat == true or info.Open ~= true then
        return false
    end
    if type(info.Items) == "number" then
        return info.Items <= 0
    end
    return info.Count == nil or (tonumber(info.Count) or 0) <= 0
end
function build.recyclableBox(info)
    if type(info) ~= "table" or info.Kind ~= "Box" then
        return false
    end
    if info.Flat == true then
        return true
    end
    if info.Open ~= true then
        return false
    end
    if type(info.Content) == "string" and info.Content ~= "" then
        return false
    end
    if type(info.Items) == "number" and info.Items > 0 then
        return false
    end
    if info.PartId == "Box_LeadBox" then
        return (tonumber(info.Count) or 0) <= 0
    end
    return info.Count == nil or (tonumber(info.Count) or 0) <= 0
end
function build.premiseBuy(current, nextTier, price, cash, reserve)
    if type(nextTier) ~= "string" or nextTier == "" or nextTier == current then
        return false
    end
    if not price or not cash or not reserve then
        return false
    end
    return cash >= price + reserve
end
function build.powerFits(capacity, used, draw, marginPct)
    if not capacity or not used or not draw then
        return true
    end
    if draw <= 0 then
        return true
    end
    local margin = math.max(0, tonumber(marginPct) or 0) / 100
    return used + draw * (1 + margin) <= capacity
end
function build.sellableBare(info)
    return type(info) == "table"
        and info.Kind == "Case"
        and info.built == false
        and info.racked ~= true
        and (tonumber(info.sellPrice) or 0) > 0
end
function build.dealAction(active, offers)
    for _, deal in ipairs(active or {}) do
        if
            type(deal) == "table"
            and deal.id ~= nil
            and (tonumber(deal.work) or 0) > 0
            and (tonumber(deal.done) or 0) >= tonumber(deal.work)
        then
            return { verb = "Collect", arg = deal.id }
        end
    end
    local best, bestRate
    for _, offer in ipairs(offers or {}) do
        if
            type(offer) == "table"
            and offer.ok == true
            and offer.picky ~= true
            and offer.n ~= nil
            and (tonumber(offer.pays) or 0) > 0
            and (tonumber(offer.seconds) or 0) > 0
        then
            local rate = tonumber(offer.pays) / tonumber(offer.seconds)
            if not best or rate > bestRate then
                best, bestRate = offer, rate
            end
        end
    end
    if best then
        return { verb = "Sign", arg = best.n, pays = best.pays }
    end
    return nil
end
function build.nextOffBreaker(list)
    for _, entry in ipairs(list or {}) do
        if type(entry) == "table" and type(entry.id) == "number" and entry.on == false then
            return entry.id
        end
    end
    return nil
end
function build.trainAction(info, pausedByUs)
    if type(info) ~= "table" then
        return nil
    end
    if info.phase == "Heat" and not pausedByUs then
        return "Pause"
    end
    if pausedByUs and info.phase ~= "Heat" and info.phase ~= "Offline" then
        return "Resume"
    end
    if info.phase == "Ready" then
        return "Start"
    end
    if type(info.line) == "string" and info.line:match("^Start the Gen") then
        return "Start"
    end
    return nil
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
    name, pct = runProgress("  STUDY BUDDY   12.4%  ")
    assert(name == "STUDY BUDDY" and pct == 12.4 and not runProgress(nil))
    local rate, eta, eff = runStats({ start = 0, score = 100, percent = 20, tf = 5 }, 60, 130, 40, 5)
    assert(rate == 30 and eta == 180 and eff == 6)
    assert(not runStats({ start = 0, score = 100, percent = 20, tf = 5 }, 60, 130, 40, 0))
    assert(not runStats({ start = 0, score = 100, percent = 20, tf = 5 }, 60, 130, 40, nil))
    assert(select(2, runStats({ start = 0, percent = 100, tf = 5 }, 60, nil, 100, 5)) == 0)
    assert(trainingTimer("TEST IN", "5:44") == 344 and trainingTimer("TEST IN", "0:00") == 0)
    assert(not trainingTimer("RANK", "#24") and not trainingTimer("TEST IN", "1:99"))
    assert(trainingTimer("TEST IN", " 5:44 ") == 344 and not trainingTimer("TEST IN", nil))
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
    assert(not amount(nil) and not amount(100) and not amount(string.rep("9", 400)))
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
    assert(duration(3600000000000) == "1000000000:00:00" and duration(math.huge) == "—")
    assert(not power(string.rep("9", 307) .. " GW / 1 GW"))
    assert(maxUnits(1500, 100, 1200, 300, 100) == 3 and maxUnits(150, 100, 1200, 300, 0) == 1)
    assert(maxUnits(150, 100, 0, 0, 1) == 0 and not maxUnits(150, 0, 0, 0, 0))
    assert(maxUnits(1500, 100, 1200, 100, 100, 1000) == 5)
    assert(maxUnits(150, 100, 1000, 0, 0, 200) == 0)
    assert(not maxUnits(150, 100, 1200, -1, 0) and not maxUnits(math.huge, 100, 1200, 0, 0))
    assert(fits(500, 400, 300, 200, 100, 100) and not fits(500, 400, 300, 200, 100, 101))
    assert(fits(500, 400, 300, -1, 100, 0) == nil)
    assert(not total(1e308, 2, nil, 0))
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
    assert(build.kindFits({ Kind = "Ram", Form = "Server" }, { Kind = "Ram", Form = "Server" }))
    assert(not build.kindFits({ Kind = "Storage", Form = "Server" }, { Kind = "Ram", Form = "Server" }))
    assert(build.kindFits({ Kind = "Gpu", Form = "Liquid" }, { Kind = "Gpu", Form = "Server" }, function(part)
        return part.Form == "Liquid"
    end))
    assert(build.kindFits({ Kind = "Gpu", Form = "Liquid" }, { Kind = "Gpu", Form = "Server", Fits = { "Liquid" } }))
    local stockA = { def = { Kind = "Storage", Form = "Server" } }
    local stockB = { def = { Kind = "Ram", Form = "Server" } }
    assert(build.pickStock({ Kind = "Ram", Form = "Server" }, { stockA, stockB }) == stockB)
    assert(not build.pickStock({ Kind = "Fan", Form = "Server" }, { stockA, stockB }))
    assert(build.rackFreeRail({ [1] = true, [2] = true }, 4) == 3)
    assert(build.rackFreeRail({ [1] = true, [2] = true, [3] = true, [4] = true }, 4) == nil)
    assert(build.rackAccepts({ Kind = "Case", Form = "Server" }, { Kind = "Rack" }, true))
    assert(build.rackAccepts({ Kind = "Case", Form = "Server", Liquid = true }, { Kind = "Rack", Liquid = true }, true))
    assert(not build.rackAccepts({ Kind = "Case", Form = "Server", Liquid = true }, { Kind = "Rack" }, true))
    assert(not build.rackAccepts({ Kind = "Case", Form = "Server" }, { Kind = "Rack" }, false))
    assert(not build.rackAccepts({ Kind = "Case" }, { Kind = "Rack" }, true))
    assert(build.nodeBuilt({ { Kind = "Motherboard", Part = { Id = "BoardTwin" } }, { Kind = "Cpu" } }))
    assert(not build.nodeBuilt({ { Kind = "Motherboard" }, { Kind = "Cpu", Part = { Id = "CpuRidge" } } }))
    assert(not build.nodeBuilt({}))
    assert(build.restY(0.2, 0.9) == 0.65 and build.restY(nil, 0.9) == nil)
    assert(build.portCandidates("Net3")[1] == "Net3" and build.portCandidates("Net3")[2] == "Switch/Net3")
    assert(build.portCandidates("Up1")[2] == "Switch/Up1" and build.portCandidates("CoolIn")[2] == "Manifold/CoolIn")
    assert(build.portCandidates("Pdu2")[2] == "Pdu/Pdu2" and build.portCandidates("Power")[2] == nil)
    local bays = bayPlan(2, 3, "A1, b02 A1")
    assert(#bays == 4 and bays[1] == "A2" and bays[4] == "B3")
    assert(not bayPlan(2, 3, "C1") and #bayPlan(1, 1, "A1") == 0)
    local ready, missing = stockPlan(3, "Motherboard:1:2, GPU:2:4")
    assert(ready == 2 and missing[1] == "Motherboard ×1" and missing[2] == "GPU ×2")
    assert(stockPlan(2, "CPU:1:3") == 2 and not stockPlan(2, "CPU:0:1"))
    assert(not stockPlan(2, "CPU:1:3,cpu:1:3") and not stockPlan(2, "CPU:1:3,"))
    assert(build.requiredEmpty({ Kind = "Motherboard" }) and build.requiredEmpty({ Kind = "Cpu", Need = true }))
    assert(not build.requiredEmpty({ Kind = "Ram" }) and not build.requiredEmpty({ Kind = "Cpu", Need = true, Part = {} }))
    assert(build.freeBay({ "A1", "A2" }, { A1 = true }) == "A2" and build.freeBay({ "A1" }, { A1 = true }) == nil)
    assert(build.bayFitY(0.2, 6.4) == 3.4 and build.bayFitY(nil, 2) == nil)
    assert(build.leadDeficit(10, 4) == 6 and build.leadDeficit(2, 9) == 0 and build.leadDeficit(nil, nil) == 0)
    assert(build.flattenableBox({ Kind = "Box", Open = true, Items = 0 }))
    assert(not build.flattenableBox({ Kind = "Box", Open = true, Items = 2 }))
    assert(not build.flattenableBox({ Kind = "Box", Open = false, Count = 0 }))
    assert(build.recyclableBox({ Kind = "Box", Flat = true }))
    assert(build.recyclableBox({ Kind = "Box", PartId = "Box_LeadBox", Open = true, Content = "", Count = 0 }))
    assert(not build.recyclableBox({ Kind = "Box", PartId = "Box_LeadBox", Open = true, Content = "", Count = 3 }))
    assert(not build.recyclableBox({ Kind = "Box", Open = true, Content = "GpuBudget", Count = 0 }))
    assert(build.premiseBuy("Garage", "Apartment", 100, 150, 50))
    assert(not build.premiseBuy("BigWarehouse", nil, 100, 1e9, 0))
    assert(not build.premiseBuy("Garage", "Apartment", 100, 149, 50))
    assert(build.trainAction({ phase = "Ready" }) == "Start")
    assert(build.trainAction({ phase = "Heat" }) == "Pause")
    assert(build.trainAction({ phase = "Training" }, true) == "Resume")
    assert(build.trainAction({ phase = "Training" }) == nil)
    assert(build.trainAction({ phase = "Waiting", line = "Start the Gen 8 run" }) == "Start")
    assert(build.nextOffBreaker({ { id = 1, on = true }, { id = 3, on = false } }) == 3)
    assert(build.nextOffBreaker({ { id = 1, on = true } }) == nil and build.nextOffBreaker(nil) == nil)
    assert(build.powerFits(1000, 800, 100, 10) and not build.powerFits(1000, 800, 200, 10))
    assert(build.powerFits(nil, nil, 99999, 10) and build.powerFits(1000, 999, 0, 10))
    assert(build.sellableBare({ Kind = "Case", built = false, sellPrice = 1250 }))
    assert(not build.sellableBare({ Kind = "Case", built = true, sellPrice = 1250 }))
    assert(not build.sellableBare({ Kind = "Case", built = false, racked = true, sellPrice = 1250 }))
    local deal = build.dealAction({ { id = 7, done = 10, work = 10 } }, {})
    assert(deal and deal.verb == "Collect" and deal.arg == 7)
    deal = build.dealAction({}, {
        { n = 1, ok = true, pays = 100, seconds = 10 },
        { n = 2, ok = true, pays = 1000, seconds = 1000 },
        { n = 3, ok = false, pays = 99999, seconds = 1 },
        { n = 4, ok = true, pays = 99999, seconds = 1, picky = true },
    })
    assert(deal and deal.verb == "Sign" and deal.arg == 1)
    assert(build.dealAction({}, { { n = 1, ok = false, pays = 5, seconds = 1 } }) == nil)
    return
end

local library = assert(getgenv().NSMW_GUI, "Load Build an AI through loader.luau")
local player = game:GetService("Players").LocalPlayer
local version = "1.10.0"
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
    if not finite(n) then
        return "—"
    end
    if n ~= 0 and math.abs(n) < 0.01 then
        return string.format("%.3g", n) .. (unit or "")
    end
    return string.format("%.2f", n):gsub("%.?0+$", "") .. (unit or "")
end
local function money(n)
    return finite(n) and "$" .. fmt(n) or "—"
end

local updateBuildPlanner
do
    local tab = ui:create_tab("Build planner", "file:panels", "Main")
    local bays = tab:create_group("Rack bays · manual", "left")
    local rows = slider(bays, "PlanBayRows", "Rows (A–Z)", 1, 26, 6, "")
    local columns = slider(bays, "PlanBayColumns", "Bays per row", 1, 30, 10, "")
    local occupied = input(bays, "PlanOccupiedBays", "Occupied bays", "e.g. A1, A2, B3")
    local freeBays = label(bays, "Free bays")
    bays:create_label({ text = "Enter every occupied bay. Blank means all bays are free." })

    local assembly = tab:create_group("Assembly and restock · manual", "right")
    local nodes = slider(assembly, "PlanNodes", "Target nodes", 1, 100, 1, "")
    local recipe = input(assembly, "PlanRecipe", "Part:per node:stock", "CPU:2:4,GPU:4:8")
    local ready = label(assembly, "Complete nodes from stock")
    local missing = label(assembly, "Missing components")
    assembly:create_label({ text = "List every required compatible component, including chassis and motherboard. Separate parts with commas." })

    local cleanup = tab:create_group("Recycling checklist · manual", "left")
    local boxes = input(cleanup, "PlanEmptyBoxes", "Empty boxes", "0")
    local pallets = input(cleanup, "PlanEmptyPallets", "Empty pallets", "0")
    local flattened = input(cleanup, "PlanFlattened", "Already flattened", "0")
    local cleanupResult = label(cleanup, "Remaining cleanup")
    cleanup:create_label({ text = "Count only empty packaging. Flatten unflattened items, then recycle eligible packaging at the bin." })

    local swap = tab:create_group("Node replacement · manual", "right")
    local oldCompute = input(swap, "PlanOldCompute", "Old node TF", "50")
    local oldWatts = input(swap, "PlanOldWatts", "Old node watts", "200")
    local newCompute = input(swap, "PlanNewCompute", "New node TF", "100")
    local newWatts = input(swap, "PlanNewWatts", "New node watts", "250")
    local swapResult = label(swap, "Projected site after swap")

    local premises = tab:create_group("Premises upgrade · manual", "left")
    local price = input(premises, "PlanPremisesPrice", "Upgrade price", "100K")
    local capacity = input(premises, "PlanPremisesCapacity", "New capacity (W)", "144K")
    local cashReserve = input(premises, "PlanPremisesReserve", "Cash reserve", "0")
    local premiseResult = label(premises, "Projected budget and load")

    updateBuildPlanner = function(cash, tf, used, cap)
        local free = bayPlan(rows:get_value(), columns:get_value(), occupied:get_value())
        local available = "Invalid bay list"
        if free then
            available = #free .. " free"
            if #free > 0 then
                available ..= " · " .. table.concat(free, ", ", 1, math.min(#free, 12))
                if #free > 12 then
                    available ..= " …"
                end
            end
        end
        put(freeBays, available)
        local count, shortage = stockPlan(nodes:get_value(), recipe:get_value())
        put(ready, count and (count .. " / " .. nodes:get_value()) or "Enter a valid recipe")
        put(missing, shortage and (#shortage > 0 and table.concat(shortage, "\n") or "Stock sufficient") or "—")

        local b = whole(boxes:get_value(), 0, 1000000)
        local p = whole(pallets:get_value(), 0, 1000000)
        local f = whole(flattened:get_value(), 0, 1000000)
        put(cleanupResult, b and p and f and f <= b + p and ((b + p - f) .. " to flatten · " .. (b + p) .. " to recycle") or "Enter all three valid counts")

        local beforeTF, beforeW = amount(oldCompute:get_value()), amount(oldWatts:get_value())
        local afterTF, afterW = amount(newCompute:get_value()), amount(newWatts:get_value())
        local projectedTF = tf and beforeTF and afterTF and tf >= beforeTF and tf - beforeTF + afterTF
        local projectedW = used and beforeW and afterW and used >= beforeW and used - beforeW + afterW
        if finite(projectedTF) and finite(projectedW) and cap then
            put(swapResult, fmt(projectedTF, " TF") .. " · " .. fmt(projectedW, " W") .. " · " .. fmt(projectedW / cap * 100, "% load"))
        else
            put(swapResult, "Enter node specs and wait for live site readings")
        end

        local cost, newCap = amount(price:get_value()), amount(capacity:get_value())
        local keep = cashReserve:get_value() == "" and 0 or amount(cashReserve:get_value())
        if cash and used and cost and newCap and newCap > 0 and keep then
            local left = cash - cost - keep
            put(premiseResult, (left >= 0 and (money(left) .. " above reserve") or ("Need " .. money(-left))) .. " · " .. fmt(used / newCap * 100, "% load"))
        else
            put(premiseResult, "Enter price, capacity and reserve; wait for HUD")
        end
    end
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

local autoBuildTick, autoTrainTick, autoPremiseTick, autoBreakerTick, autoFullTick, autoDealTick
local latestTrain = { phase = "Waiting", line = "", title = "" }
do
    local http = game:GetService("HttpService")
    local collection = game:GetService("CollectionService")
    local okMachine, Machine = pcall(function()
        return require(game:GetService("ReplicatedStorage").Shared.Core.Machine)
    end)
    if not okMachine or type(Machine) ~= "table" then
        Machine = nil
    end
    local partCache, socketCache, blockedUntil, drawCache = {}, {}, {}, {}
    local nodeCursor = 0
    local restockBusy, restockRetryAt, trainBusy, trainRetryAt, pausedByUs = false, 0, false, 0, false
    local premiseBusy, premiseRetryAt = false, 0
    local breakerBusy, breakerRetryAt = false, 0
    local panelCache = { lot = nil, panel = nil, handles = {} }
    local okEconomy, Economy = pcall(function()
        return require(game:GetService("ReplicatedStorage").Shared.Core.Economy)
    end)
    if not okEconomy or type(Economy) ~= "table" then
        Economy = nil
    end
    local shopById2, shopMax2 = {}, 10
    if Economy then
        local okCatalogue, groups = pcall(Economy.Catalogue)
        if okCatalogue and type(groups) == "table" then
            for _, group2 in ipairs(groups) do
                for _, item in ipairs(group2.Items or {}) do
                    if item.Id and type(item.Price) == "number" then
                        shopById2[item.Id] = item
                    end
                end
            end
        end
        local okMax, most = pcall(Economy.MaxQuantity, player:GetAttribute("CratePremises"))
        if okMax and type(most) == "number" and most >= 1 then
            shopMax2 = math.floor(most)
        end
    end
    local okMoving, Moving = pcall(function()
        return require(game:GetService("ReplicatedStorage").Shared.Core.Moving)
    end)
    if not okMoving or type(Moving) ~= "table" then
        Moving = nil
    end
    local trainGroup = auto:create_group("Auto training / premises", "right")
    local fullAuto
    local autoTrain = toggle(trainGroup, "AutoTraining", "Auto training", false)
    local autoPremise = toggle(trainGroup, "AutoPremise", "Auto-buy next premises", false)
    local autoBreaker = toggle(trainGroup, "AutoBreakerReset", "Auto-reset breakers", false)
    fullAuto = toggle(trainGroup, "FullAuto", "FULL AUTO (all features)", false, function(on)
        local gui = getgenv().nsmwGuiRef
        local byFlag = gui and gui._byFlag
        if not byFlag then
            return
        end
        for _, flagName in ipairs({
            "AutoBuild",
            "BuildInstall",
            "BuildRack",
            "BuildCables",
            "BuildOpen",
            "BuildBolt",
            "BuildComplete",
            "BuildUnrack",
            "BuildRecycle",
            "BuildRestock",
            "AutoTraining",
            "AutoPremise",
            "AutoBreakerReset",
            "AutoDeal",
        }) do
            local target = byFlag[flagName]
            if target and target:get_value() ~= on then
                target:set_value(on, true)
            end
        end
    end)
    local premiseReserve = input(trainGroup, "PremiseReserve", "Premises cash reserve", "0")
    local trainStatus = label(trainGroup, "Training status")
    put(trainStatus, "Off")
    local premiseStatus = label(trainGroup, "Premises status")
    put(premiseStatus, "Off")
    local breakerStatus = label(trainGroup, "Breaker status")
    put(breakerStatus, "Off")
    local autoDeal = toggle(trainGroup, "AutoDeal", "Auto deals", false)
    local dealStatus = label(trainGroup, "Deal status")
    put(dealStatus, "Off")

    local group = auto:create_group("Auto build", "left")
    local buildOn = toggle(group, "AutoBuild", "Auto build", false)
    local buildInstall = toggle(group, "BuildInstall", "Install components", true)
    local buildRack = toggle(group, "BuildRack", "Rack nodes", true)
    local buildCables = toggle(group, "BuildCables", "Plug cables", true)
    local buildOpen = toggle(group, "BuildOpen", "Open boxes / pallets", true)
    local buildBolt = toggle(group, "BuildBolt", "Bolt loose racks", true)
    local buildComplete = toggle(group, "BuildComplete", "Assemble complete nodes first", true)
    local buildUnrack = toggle(group, "BuildUnrack", "Unrack bare nodes to finish", true)
    local buildRecycle = toggle(group, "BuildRecycle", "Flatten + recycle empty boxes", true)
    local buildRestock = toggle(group, "BuildRestock", "Smart restock (auto-buy)", false)
    local restockReserve = input(group, "RestockReserve", "Restock cash reserve", "e.g. 10K")
    local buildPowerGuard = toggle(group, "BuildPowerGuard", "Power-aware racking", true)
    local powerMargin = slider(group, "PowerMargin", "Power headroom margin", 0, 50, 10, "%")
    local buildSellBare = toggle(group, "BuildSellBare", "Sell bare loose nodes", false)
    local buildStatus = label(group, "Build status")
    put(buildStatus, "Off")
    group:create_label({
        text = "Uses your lot's remotes. Installs loose and hot-swap parts, racks top nodes, plugs leads from open boxes, opens boxes and flattens empty pallets.",
    })

    local busy, retryAt, wasOn, notice = false, 0, false, nil

    local function setStatus(text)
        if notice ~= text then
            notice = text
            put(buildStatus, text)
        end
    end

    local function remote(name)
        local replicated = game:GetService("ReplicatedStorage")
        local shared = replicated:FindFirstChild("Shared")
        local util = shared and shared:FindFirstChild("RBXUtil")
        local net = util and util:FindFirstChild("Net")
        return net and net:FindFirstChild(name) or nil
    end

    local function invoke(name, ...)
        local target = remote(name)
        if not target then
            return false, "NoRemote", "Remote unavailable"
        end
        local args = table.pack(...)
        local function fire()
            local ok, a, b, c = pcall(function()
                return target:InvokeServer(table.unpack(args, 1, args.n))
            end)
            if not ok then
                return false, "Error", tostring(a)
            end
            return a == true, b, c
        end
        local okCall, a, b, c = fire()
        if not okCall and a == "TooFar" then
            task.wait(0.3)
            okCall, a, b, c = fire()
        end
        return okCall, a, b, c
    end

    local function partIntent(action, ...)
        return invoke("RF/PartIntent", action, ...)
    end

    local function powerIntent(action, ...)
        return invoke("RF/PowerIntent", action, ...)
    end

    local function partDef(partId)
        if type(partId) ~= "string" or not Machine then
            return nil
        end
        local cached = partCache[partId]
        if cached ~= nil then
            return cached or nil
        end
        local ok, def = pcall(Machine.Part, partId)
        if ok and type(def) == "table" then
            partCache[partId] = def
            return def
        end
        partCache[partId] = false
        return nil
    end

    local function fitsSocket(def, socket)
        if Machine and type(Machine.Fits) == "function" then
            local ok, result = pcall(Machine.Fits, def, socket)
            if ok then
                return result == true
            end
        end
        if def.Form == socket.Form then
            return true
        end
        return type(socket.Fits) == "table" and table.find(socket.Fits, def.Form) ~= nil
    end

    local function nodeSockets(node)
        local json = node:GetAttribute("MachineJson")
        if type(json) ~= "string" or not Machine then
            return {}
        end
        local cached = socketCache[node]
        if cached and cached.json == json then
            return cached.sockets
        end
        local ok, sockets = pcall(function()
            return Machine.Sockets(Machine.Deserialise(http:JSONDecode(json)))
        end)
        if not ok or type(sockets) ~= "table" then
            sockets = {}
        end
        socketCache[node] = { json = json, sockets = sockets }
        return sockets
    end

    local function nodeDraw(node)
        local json = node:GetAttribute("MachineJson")
        if type(json) ~= "string" or not Machine then
            return 0
        end
        local cached = drawCache[node]
        if cached and cached.json == json then
            return cached.draw
        end
        local draw = 0
        local ok, data = pcall(function()
            return Machine.Deserialise(http:JSONDecode(json))
        end)
        if ok then
            local okDraw, value = pcall(Machine.Draw, data)
            if okDraw and type(value) == "number" then
                draw = value
            else
                local okSummary, summary = pcall(Machine.Summary, data)
                if okSummary and type(summary) == "table" then
                    draw = tonumber(summary.Draw) or 0
                end
            end
        end
        drawCache[node] = { json = json, draw = draw }
        return draw
    end

    local function positionOf(target)
        if typeof(target) == "Vector3" then
            return target
        end
        if typeof(target) ~= "Instance" then
            return nil
        end
        if target:IsA("Attachment") then
            return target.WorldPosition
        end
        if target:IsA("BasePart") then
            return target.Position
        end
        if target:IsA("Model") then
            local ok, pivot = pcall(function()
                return target:GetPivot()
            end)
            if ok then
                return pivot.Position
            end
            if target.PrimaryPart then
                return target.PrimaryPart.Position
            end
        end
        local root = target:FindFirstChild("Root")
        if root and root:IsA("BasePart") then
            return root.Position
        end
    end

    local function ownedLot()
        local street = workspace:FindFirstChild("Street")
        local lots = street and street:FindFirstChild("Lots")
        if not lots then
            return nil
        end
        for _, lot in ipairs(lots:GetChildren()) do
            if lot:GetAttribute("OwnerUserId") == player.UserId then
                return lot
            end
        end
    end

    local floorCache = {}
    local function lotFloors(lot)
        local cached = floorCache[lot]
        if cached then
            return cached
        end
        local list = {}
        local building = lot:FindFirstChild("Building")
        local roof = building and building:FindFirstChild("Roof")
        if building then
            for _, part in ipairs(building:GetDescendants()) do
                if part:IsA("BasePart") and part.Name:find("Floor") and not (roof and part:IsDescendantOf(roof)) then
                    local size = part.Size
                    local cf = part.CFrame
                    if math.abs(cf.UpVector.Y) > 0.9 and size.X > 2 and size.Z > 2 then
                        list[#list + 1] = {
                            top = part.Position.Y + size.Y / 2,
                            center = Vector3.new(part.Position.X, 0, part.Position.Z),
                            halfX = size.X / 2,
                            halfZ = size.Z / 2,
                        }
                    end
                end
            end
        end
        floorCache[lot] = list
        return list
    end

    local function floorTopAt(lot, pos)
        local floors = lotFloors(lot)
        local best, fallback
        for _, floor in ipairs(floors) do
            if math.abs(pos.X - floor.center.X) <= floor.halfX and math.abs(pos.Z - floor.center.Z) <= floor.halfZ then
                if not fallback or floor.top < fallback then
                    fallback = floor.top
                end
                if floor.top <= pos.Y + 0.6 and (not best or floor.top > best) then
                    best = floor.top
                end
            end
        end
        return best or fallback
    end

    local function projectToLot(lot, pos)
        local floors = lotFloors(lot)
        local best, bestDistance
        for _, floor in ipairs(floors) do
            local margin = 1.6
            local x = math.clamp(pos.X, floor.center.X - math.max(floor.halfX - margin, 0), floor.center.X + math.max(floor.halfX - margin, 0))
            local z = math.clamp(pos.Z, floor.center.Z - math.max(floor.halfZ - margin, 0), floor.center.Z + math.max(floor.halfZ - margin, 0))
            local candidate = Vector3.new(x, floor.top, z)
            local distance = (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(x, 0, z)).Magnitude
            if
                not best
                or distance < bestDistance - 0.01
                or (distance <= bestDistance + 0.01 and candidate.Y < best.Y)
            then
                best, bestDistance = candidate, distance
            end
        end
        return best, bestDistance
    end

    local function moveNear(target)
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not root or not root:IsA("BasePart") then
            return false
        end
        local pos = positionOf(target)
        if not pos then
            return false
        end
        local current = root.Position
        local function face()
            local flat = Vector3.new(pos.X, current.Y, pos.Z)
            if (flat - current).Magnitude > 0.1 then
                root.CFrame = CFrame.lookAt(current, flat)
            end
        end
        if (current - pos).Magnitude <= 6.5 then
            face()
            return true
        end
        local lot = ownedLot()
        local floorTop = lot and floorTopAt(lot, pos) or nil
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local hip = humanoid and humanoid.HipHeight or 0
        local lift = math.max(hip, 0) + root.Size.Y / 2
        if lift <= 0 then
            lift = 2.7
        end
        local standingY = (floorTop or math.max(pos.Y - lift, 0)) + lift
        local dx, dz = current.X - pos.X, current.Z - pos.Z
        local horizontal = math.sqrt(dx * dx + dz * dz)
        if horizontal < 0.5 then
            dx, dz = 0, 1
        else
            dx, dz = dx / horizontal, dz / horizontal
        end
        local overlapParams = OverlapParams.new()
        overlapParams.FilterType = Enum.RaycastFilterType.Exclude
        overlapParams.FilterDescendantsInstances = { character }
        overlapParams.RespectCanCollide = true
        local bounds = Vector3.new(1.6, 4.5, 1.6)
        local spot
        for _, angle in ipairs({ 0, 0.785, -0.785, 1.571, -1.571, 2.356, -2.356, 3.142 }) do
            local cos, sin = math.cos(angle), math.sin(angle)
            local rx, rz = dx * cos - dz * sin, dx * sin + dz * cos
            local candidate = Vector3.new(pos.X + rx * 3, standingY, pos.Z + rz * 3)
            if not lot or floorTopAt(lot, candidate) then
                if #workspace:GetPartBoundsInBox(CFrame.new(candidate), bounds, overlapParams) == 0 then
                    spot = candidate
                    break
                end
            end
        end
        spot = spot or Vector3.new(pos.X + dx * 3, standingY, pos.Z + dz * 3)
        current = spot
        local flat = Vector3.new(pos.X, spot.Y, pos.Z)
        root.CFrame = if (flat - spot).Magnitude > 0.1 then CFrame.lookAt(spot, flat) else CFrame.new(spot)
        task.wait(0.25)
        return true
    end

    local function uidOf(obj)
        local uid = obj:GetAttribute("Uid")
        if type(uid) == "string" then
            return uid
        end
        return obj.Name
    end

    local function rootSizeOf(model)
        local root = model:FindFirstChild("Root")
        if root and root:IsA("BasePart") then
            return root.Size
        end
        if model:IsA("BasePart") then
            return model.Size
        end
        if model:IsA("Model") and model.PrimaryPart then
            return model.PrimaryPart.Size
        end
        return Vector3.new(1, 1, 1)
    end

    local function putDownModel(model, aroundPos, objectsFolder, lot)
        if not aroundPos then
            return false, "No position"
        end
        local size = rootSizeOf(model)
        local character = player.Character
        local exclude = { model }
        if character then
            table.insert(exclude, character)
        end
        local overlapParams = OverlapParams.new()
        overlapParams.FilterType = Enum.RaycastFilterType.Exclude
        overlapParams.FilterDescendantsInstances = exclude
        overlapParams.RespectCanCollide = true
        local bounds = Vector3.new(
            math.max(size.X * 0.9, 0.1),
            math.max(size.Y * 0.9, 0.1),
            math.max(size.Z * 0.9, 0.1)
        )
        local anchor = aroundPos
        if lot then
            local projected = projectToLot(lot, aroundPos)
            if projected then
                anchor = projected
            end
        end
        local offsets = { { 0, 0 } }
        for _, r in ipairs({ 3, 6, 9, 12, 15 }) do
            offsets[#offsets + 1] = { 0, -r }
            offsets[#offsets + 1] = { 0, r }
            offsets[#offsets + 1] = { -r, 0 }
            offsets[#offsets + 1] = { r, 0 }
            offsets[#offsets + 1] = { -r, -r }
            offsets[#offsets + 1] = { r, -r }
            offsets[#offsets + 1] = { -r, r }
            offsets[#offsets + 1] = { r, r }
        end
        local lastCode = "NoSpot"
        for _, offset in ipairs(offsets) do
            local x, z = anchor.X + offset[1], anchor.Z + offset[2]
            local cf = CFrame.new(x, anchor.Y + size.Y / 2, z)
            if lot then
                local _, outside = projectToLot(lot, Vector3.new(x, anchor.Y, z))
                if outside and outside > 0.01 then
                    continue
                end
            end
            if #workspace:GetPartBoundsInBox(cf, bounds, overlapParams) == 0 then
                if moveNear(cf.Position) then
                    local ok, code, text = partIntent("PutDown", uidOf(model), cf, nil)
                    if ok then
                        return true
                    end
                    lastCode = tostring(code or text or "?")
                    if code ~= "Obstructed" and code ~= "NoSurface" then
                        return false, lastCode
                    end
                end
            end
        end
        return false, lastCode
    end

    local function blocked(uid, now)
        local untilAt = blockedUntil[uid]
        if untilAt and now < untilAt then
            return true
        end
        if untilAt then
            blockedUntil[uid] = nil
        end
        return false
    end

    local function enclosed(uid, idx)
        local current = idx.byUid[uid]
        local isPallet = current ~= nil and current:GetAttribute("PartId") == "Box_Pallet"
        for _ = 1, 16 do
            if not current then
                return false
            end
            local on = current:GetAttribute("On")
            if type(on) ~= "string" or current:GetAttribute("State") ~= "Loose" then
                return false
            end
            local parent = idx.byUid[on]
            if not parent then
                return false
            end
            local partId = parent:GetAttribute("PartId")
            if partId == "Box_Container" and parent:GetAttribute("Open") ~= true then
                return true
            end
            if partId == "Box_Pallet" and parent:GetAttribute("Flat") ~= true then
                if not isPallet and parent:GetAttribute("Open") ~= true then
                    return true
                end
                isPallet = true
            end
            current = parent
        end
        return false
    end

    local function scanLot(lot)
        local objects = lot:FindFirstChild("Objects")
        if not objects then
            return nil
        end
        local idx = {
            lot = lot,
            objects = objects,
            byUid = {},
            cover = {},
            racks = {},
            rackNodes = {},
            occupied = {},
            nodes = {},
            stock = {},
            boxes = {},
            leadBoxes = {},
            sources = {},
            rackedBare = {},
            leadStock = {},
            stockCounts = {},
            looseRacks = {},
            bayParts = {},
            bayUsed = {},
            freeRails = 0,
        }
        local children = objects:GetChildren()
        for _, obj in ipairs(children) do
            idx.byUid[uidOf(obj)] = obj
            local on = obj:GetAttribute("On")
            local kind = obj:GetAttribute("Kind")
            if on ~= nil and (kind == "Box" or kind == "Case") then
                idx.cover[on] = (idx.cover[on] or 0) + 1
            end
        end
        for _, obj in ipairs(children) do
            local uid = uidOf(obj)
            local kind = obj:GetAttribute("Kind")
            local state = obj:GetAttribute("State")
            local partId = obj:GetAttribute("PartId")
            local on = obj:GetAttribute("On")
            local parent = on and idx.byUid[on]
            local def = partDef(partId)
            if kind == "Rack" then
                idx.racks[#idx.racks + 1] = obj
                idx.rackNodes[uid] = {}
                local bay = obj:GetAttribute("Bay")
                if type(bay) == "string" and bay ~= "" then
                    idx.bayUsed[bay] = true
                end
                if obj:GetAttribute("Bolted") ~= true and state == "Loose" then
                    idx.looseRacks[#idx.looseRacks + 1] = obj
                end
            elseif kind == "Case" and def and def.Kind == "Case" and def.Form == "Server" then
                local heldByMe = state == "Held" and obj:GetAttribute("Holder") == player.UserId
                if state == "Loose" or heldByMe then
                    idx.nodes[#idx.nodes + 1] = obj
                    if state == "Loose" and parent and parent:GetAttribute("Kind") == "Rack" then
                        local rail = obj:GetAttribute("Rail")
                        if type(rail) == "number" then
                            idx.occupied[on] = idx.occupied[on] or {}
                            idx.occupied[on][rail] = true
                            idx.rackNodes[on] = idx.rackNodes[on] or {}
                            table.insert(idx.rackNodes[on], obj)
                            if not build.nodeBuilt(nodeSockets(obj)) then
                                idx.rackedBare[#idx.rackedBare + 1] = obj
                            end
                        end
                    end
                end
            elseif kind == "Box" then
                idx.boxes[#idx.boxes + 1] = obj
                if partId == "Box_LeadBox" and obj:GetAttribute("Flat") ~= true then
                    idx.leadBoxes[#idx.leadBoxes + 1] = obj
                    local contains = obj:GetAttribute("Contains")
                    if type(contains) == "string" and contains ~= "" then
                        idx.leadStock[contains] = (idx.leadStock[contains] or 0) + (tonumber(obj:GetAttribute("Count")) or 0)
                    end
                end
            elseif state == "Loose" and def and def.Kind and def.Kind ~= "Box" and def.Kind ~= "Rack" and def.Kind ~= "Case" then
                if def.Id then
                    idx.stockCounts[def.Id] = (idx.stockCounts[def.Id] or 0) + 1
                end
                if on == nil then
                    idx.stock[#idx.stock + 1] = { model = obj, def = def, uid = uid, source = "floor" }
                elseif parent and parent:GetAttribute("Kind") == "Box" then
                    idx.stock[#idx.stock + 1] = {
                        model = obj,
                        def = def,
                        uid = uid,
                        source = "box",
                        box = parent,
                    }
                end
            end
        end
        table.sort(idx.racks, function(a, b)
            local ba, bb = tostring(a:GetAttribute("Bay") or ""), tostring(b:GetAttribute("Bay") or "")
            if ba ~= bb then
                return ba < bb
            end
            return a.Name < b.Name
        end)
        table.sort(idx.nodes, function(a, b)
            local ha = a:GetAttribute("State") == "Held"
            local hb = b:GetAttribute("State") == "Held"
            if ha ~= hb then
                return ha
            end
            return uidOf(a) < uidOf(b)
        end)
        table.sort(idx.stock, function(a, b)
            if a.source ~= b.source then
                return a.source == "floor"
            end
            return a.uid < b.uid
        end)
        local building = lot:FindFirstChild("Building")
        if building then
            local rackBays = building:FindFirstChild("RackBays")
            if rackBays then
                for _, bayPart in ipairs(rackBays:GetChildren()) do
                    local bayName = bayPart:GetAttribute("Bay")
                    if type(bayName) == "string" and bayName ~= "" then
                        idx.bayParts[#idx.bayParts + 1] = { name = bayName, part = bayPart }
                    end
                end
                table.sort(idx.bayParts, function(a, b)
                    return a.name < b.name
                end)
            end
            for _, rack in ipairs(idx.racks) do
                if rack:GetAttribute("Bolted") == true then
                    local rackDef = partDef(rack:GetAttribute("PartId"))
                    local rails = rackDef and math.floor(tonumber(rackDef.Rails) or 0) or 0
                    local usedCount = 0
                    local occupied = idx.occupied[uidOf(rack)]
                    if occupied then
                        for _ in pairs(occupied) do
                            usedCount += 1
                        end
                    end
                    idx.freeRails += math.max(0, rails - usedCount)
                end
            end
            for _, host in ipairs(collection:GetTagged("PortHost")) do
                if host:IsDescendantOf(building) then
                    local name = host.Name
                    local key
                    if name:match("^Tap%u%d+$") then
                        key = "power"
                    elseif name:match("^CTap%u%d+$") then
                        key = "coolant"
                    elseif name:match("^NetP%d+%a$") then
                        key = "net"
                    end
                    if key and host:GetAttribute("Wired") ~= false and (key == "net" or host:GetAttribute("Live") == true) then
                        for _, att in ipairs(host:GetDescendants()) do
                            if
                                att:IsA("Attachment")
                                and att.Name:match("^Port_%d+$")
                                and att:GetAttribute("Plugged") == nil
                                and att:GetAttribute("PortRole") ~= "Sink"
                            then
                                local list = idx.sources[key]
                                if not list then
                                    list = {}
                                    idx.sources[key] = list
                                end
                                list[#list + 1] = {
                                    host = host,
                                    port = string.sub(att.Name, 6),
                                    pos = att.WorldPosition,
                                }
                            end
                        end
                    end
                end
            end
        end
        return idx
    end

    local function portAttachment(host, name)
        local att = host:FindFirstChild("Port_" .. name, true)
        if att and att:IsA("Attachment") and att:GetAttribute("Plugged") == nil then
            return att
        end
    end

    local function findLeadBox(idx, cableId, targetPos, now)
        local best, bestDistance
        for _, box in ipairs(idx.leadBoxes) do
            local uid = uidOf(box)
            local count = tonumber(box:GetAttribute("Count")) or 0
            if
                count > 0
                and box:GetAttribute("Contains") == cableId
                and box:GetAttribute("Open") ~= false
                and box:GetAttribute("State") ~= "Held"
                and not idx.cover[uid]
                and not enclosed(uid, idx)
                and not blocked(uid, now)
            then
                local pos = positionOf(box)
                local distance = pos and targetPos and (pos - targetPos).Magnitude or 0
                if not best or distance < bestDistance then
                    best, bestDistance = box, distance
                end
            end
        end
        return best
    end

    local function nearestSource(idx, kind, targetPos, maxDistance)
        local list = idx.sources[kind]
        if not list or not targetPos then
            return nil
        end
        local best, bestDistance
        for _, source in ipairs(list) do
            local distance = (source.pos - targetPos).Magnitude
            if distance <= maxDistance and (not best or distance < bestDistance) then
                best, bestDistance = source, distance
            end
        end
        return best
    end

    local function doCable(box, source, sourcePort, target, targetPorts, desc, objectsFolder, lot)
        local boxUid = uidOf(box)
        local targetPos = positionOf(target)
        if not targetPos then
            return false, "No target position."
        end
        if not moveNear(box) then
            return false, "Waiting for character."
        end
        if box:GetAttribute("State") ~= "Held" then
            local took, takeCode, takeText = partIntent("Take", boxUid)
            if not took and takeCode == "TooFar" then
                task.wait(0.3)
                took, takeCode, takeText = partIntent("Take", boxUid)
            end
            if not took then
                return false, "Take box failed: " .. tostring(takeCode or takeText or "?"), boxUid
            end
        end
        local released = false
        local function release()
            if not released then
                released = putDownModel(box, positionOf(box) or targetPos, objectsFolder, lot)
            end
            return released
        end
        if not moveNear(source.host) then
            release()
            return false, "Waiting for character."
        end
        local trailing, plugFromError
        for _, portName in ipairs(build.portCandidates(sourcePort)) do
            local ok, a, b = powerIntent("PlugFrom", boxUid, source.host, portName)
            if ok then
                if type(a) == "string" and type(b) == "string" then
                    trailing = b
                    break
                elseif type(a) == "string" then
                    trailing = a
                    break
                end
            else
                plugFromError = tostring(a or b or "?")
                if
                    type(a) == "string"
                    and (
                        a == "NoPort"
                        or a == "BadPort"
                        or a == "UnknownPort"
                        or a == "NoHost"
                        or a == "NotPort"
                    )
                then
                    continue
                end
                break
            end
        end
        if not trailing then
            release()
            return false, "PlugFrom failed: " .. tostring(plugFromError or "no trailing end"), boxUid
        end
        if not moveNear(target) then
            powerIntent("PutBack")
            release()
            return false, "Waiting for character."
        end
        local plugged, plugError = false, nil
        for _, portName in ipairs(targetPorts) do
            local ok, a, b = powerIntent("Plug", trailing, target, portName)
            if ok then
                plugged = true
                break
            end
            plugError = tostring(a or b or "?")
        end
        if not plugged then
            powerIntent("PutBack")
        end
        release()
        if plugged then
            if not released then
                return false, desc .. " (box still held)", boxUid
            end
            return true, desc
        end
        return false, "Plug failed: " .. tostring(plugError or "?"), uidOf(target)
    end

    local function findClosedBox(idx, covered, now)
        for _, box in ipairs(idx.boxes) do
            local uid = uidOf(box)
            local partId = box:GetAttribute("PartId")
            local isPallet = partId == "Box_Pallet"
            local isContainer = partId == "Box_Container"
            local count = tonumber(box:GetAttribute("Count"))
            local items = tonumber(box:GetAttribute("Items"))
            local hasContent = isPallet or isContainer or (count == nil and items == nil or (count or items or 0) > 0)
            local coverOk = (covered and (isPallet or isContainer)) or (not covered and not idx.cover[uid])
            if
                box:GetAttribute("Open") == false
                and box:GetAttribute("Flat") ~= true
                and box:GetAttribute("Locked") ~= true
                and box:GetAttribute("State") ~= "Held"
                and hasContent
                and coverOk
                and not enclosed(uid, idx)
                and not blocked(uid, now)
            then
                return box
            end
        end
    end

    local function findEmptyPallet(idx, now)
        for _, box in ipairs(idx.boxes) do
            local uid = uidOf(box)
            if
                box:GetAttribute("PartId") == "Box_Pallet"
                and box:GetAttribute("Flat") ~= true
                and box:GetAttribute("Open") ~= false
                and box:GetAttribute("State") ~= "Held"
                and (tonumber(box:GetAttribute("Items")) or 1) <= 0
                and not idx.cover[uid]
                and not enclosed(uid, idx)
                and not blocked(uid, now)
            then
                return box
            end
        end
    end

    local function findStockForSocket(idx, socket, now)
        local usable = {}
        for _, candidate in ipairs(idx.stock) do
            local uid = candidate.uid
            if not blocked(uid, now) and not enclosed(uid, idx) then
                local ok = false
                if candidate.source == "floor" then
                    ok = not idx.cover[uid]
                else
                    local box = candidate.box
                    local boxUid = uidOf(box)
                    ok = box:GetAttribute("State") ~= "Held"
                        and box:GetAttribute("Open") ~= false
                        and not idx.cover[boxUid]
                        and not enclosed(boxUid, idx)
                        and not blocked(boxUid, now)
                end
                if ok then
                    usable[#usable + 1] = candidate
                end
            end
        end
        return build.pickStock(socket, usable, fitsSocket)
    end

    local function makeAction(text, blockUid, run)
        return { text = text, blockUid = blockUid, run = run }
    end

    local function boxInfo(box)
        return {
            Kind = box:GetAttribute("Kind"),
            PartId = box:GetAttribute("PartId"),
            Flat = box:GetAttribute("Flat") == true,
            Open = box:GetAttribute("Open"),
            Content = box:GetAttribute("Content"),
            Count = box:GetAttribute("Count"),
            Items = box:GetAttribute("Items"),
        }
    end

    local function findFreeBay(idx)
        for _, bay in ipairs(idx.bayParts) do
            if not idx.bayUsed[bay.name] then
                return bay
            end
        end
        return nil
    end

    local function bayFitCFrame(bayEntry, rack)
        local part = bayEntry.part
        local floorY = part.Position.Y - part.Size.Y / 2
        local height = rootSizeOf(rack).Y
        local fitY = build.bayFitY(floorY, height)
        if not fitY then
            return nil
        end
        return CFrame.new(part.Position.X, fitY, part.Position.Z) * part.CFrame.Rotation
    end

    local function findLooseRack(idx, now)
        for _, rack in ipairs(idx.looseRacks) do
            local uid = uidOf(rack)
            if not blocked(uid, now) and not enclosed(uid, idx) and not idx.cover[uid] then
                local on = rack:GetAttribute("On")
                local parent = on and idx.byUid[on]
                local accessible = true
                if parent then
                    accessible = parent:GetAttribute("Kind") == "Box"
                        and parent:GetAttribute("Open") ~= false
                        and parent:GetAttribute("State") ~= "Held"
                end
                if accessible then
                    return rack
                end
            end
        end
        return nil
    end

    local function findFlattenable(idx, now)
        for _, box in ipairs(idx.boxes) do
            local uid = uidOf(box)
            if
                build.flattenableBox(boxInfo(box))
                and box:GetAttribute("State") ~= "Held"
                and not idx.cover[uid]
                and not enclosed(uid, idx)
                and not blocked(uid, now)
            then
                return box
            end
        end
        return nil
    end

    local function findRecyclable(idx, now)
        for _, box in ipairs(idx.boxes) do
            local uid = uidOf(box)
            if
                build.recyclableBox(boxInfo(box))
                and box:GetAttribute("State") ~= "Held"
                and not idx.cover[uid]
                and not enclosed(uid, idx)
                and not blocked(uid, now)
            then
                return box
            end
        end
        return nil
    end

    local function recycleBinPos(idx)
        local building = idx.lot:FindFirstChild("Building")
        local bin = building and building:FindFirstChild("RecycleBin")
        return bin and positionOf(bin) or nil
    end

    local function cableNeeds(idx)
        local needs = { RackCord = 0, NetLeadLong = 0, CoolantHose = 0, PatchPower = 0, PatchNet = 0 }
        for _, rack in ipairs(idx.racks) do
            if rack:GetAttribute("Bolted") == true then
                local rackDef = partDef(rack:GetAttribute("PartId"))
                if rack:GetAttribute("PduLive") ~= true and portAttachment(rack, "PduIn") then
                    needs.RackCord += 1
                end
                if rack:GetAttribute("Uplinked") ~= true and portAttachment(rack, "Up1") then
                    needs.NetLeadLong += 1
                end
                if
                    rackDef
                    and rackDef.Liquid
                    and rack:GetAttribute("CoolantLive") ~= true
                    and portAttachment(rack, "CoolIn")
                then
                    needs.CoolantHose += 1
                end
            end
        end
        for _, node in ipairs(idx.nodes) do
            local on = node:GetAttribute("On")
            local parent = on and idx.byUid[on]
            if parent and parent:GetAttribute("Kind") == "Rack" then
                if portAttachment(node, "Power") then
                    needs.PatchPower += 1
                end
                if portAttachment(node, "Net") then
                    needs.PatchNet += 1
                end
            end
        end
        return needs
    end

    local function cheapestForSocket(socket)
        local best, bestPrice
        for id, item in pairs(shopById2) do
            local def = partDef(id)
            if def and def.Kind == socket.Kind and fitsSocket(def, socket) then
                if not best or item.Price < bestPrice then
                    best, bestPrice = item, item.Price
                end
            end
        end
        return best
    end

    local function restockDecision(idx, cash)
        if not cash then
            return nil
        end
        local reserve = order.reserve(restockReserve:get_value())
        if not reserve or reserve < 0 then
            return nil, "Invalid restock reserve."
        end
        local needs = cableNeeds(idx)
        for _, cableId in ipairs({ "RackCord", "PatchPower", "PatchNet", "NetLeadLong", "CoolantHose" }) do
            local deficit = build.leadDeficit(needs[cableId], idx.leadStock[cableId] or 0)
            local item = shopById2[cableId]
            if deficit > 0 and item then
                local qty = order.buyQty(deficit, item.Price, cash, reserve, shopMax2)
                if qty >= 1 then
                    return { id = cableId, qty = qty, item = item, reserve = reserve }
                end
            end
        end
        local socketGroups, socketExample = {}, {}
        for _, node in ipairs(idx.nodes) do
            local on = node:GetAttribute("On")
            local parent = on and idx.byUid[on]
            local racked = parent and parent:GetAttribute("Kind") == "Rack"
            if not racked and node:GetAttribute("State") ~= "Held" then
                for _, socket in ipairs(nodeSockets(node)) do
                    if build.requiredEmpty(socket) then
                        local key = tostring(socket.Kind) .. "|" .. tostring(socket.Form)
                        socketGroups[key] = (socketGroups[key] or 0) + 1
                        socketExample[key] = socket
                    end
                end
            end
        end
        for key, count in pairs(socketGroups) do
            local item = cheapestForSocket(socketExample[key])
            if item then
                local deficit = math.max(0, count - (idx.stockCounts[item.Id] or 0))
                if deficit > 0 then
                    local qty = order.buyQty(deficit, item.Price, cash, reserve, shopMax2)
                    if qty >= 1 then
                        return { id = item.Id, qty = qty, item = item, reserve = reserve }
                    end
                end
            end
        end
        local freeBays = #idx.bayParts - (function()
            local usedCount = 0
            for _ in pairs(idx.bayUsed) do
                usedCount += 1
            end
            return usedCount
        end)()
        local rackDeficit = math.max(0, freeBays - #idx.looseRacks)
        local wantsLiquid = false
        for _, node in ipairs(idx.nodes) do
            local nodeDef = partDef(node:GetAttribute("PartId"))
            if nodeDef and nodeDef.Liquid == true then
                wantsLiquid = true
                break
            end
        end
        local rackId = wantsLiquid and "RackR4L" or "RackR4"
        local rackItem = shopById2[rackId]
        if rackDeficit > 0 and rackItem and idx.freeRails > 0 then
            local qty = order.buyQty(math.min(rackDeficit, 4), rackItem.Price, cash, reserve, shopMax2)
            if qty >= 1 then
                return { id = rackId, qty = qty, item = rackItem, reserve = reserve }
            end
        end
        local looseNodes = 0
        for _, node in ipairs(idx.nodes) do
            local on = node:GetAttribute("On")
            local parent = on and idx.byUid[on]
            if not (parent and parent:GetAttribute("Kind") == "Rack") then
                looseNodes += 1
            end
        end
        local nodeItem = shopById2["NodeN4"]
        if looseNodes == 0 and idx.freeRails > 0 and nodeItem then
            local qty = order.buyQty(math.min(idx.freeRails, 4), nodeItem.Price, cash, reserve, shopMax2)
            if qty >= 1 then
                return { id = "NodeN4", qty = qty, item = nodeItem, reserve = reserve }
            end
        end
        return nil
    end

    local function chooseBuildAction(idx, now)
        for _, box in ipairs(idx.boxes) do
            if box:GetAttribute("State") == "Held" and box:GetAttribute("Holder") == player.UserId then
                local uid = uidOf(box)
                local desc = "Put down " .. tostring(box:GetAttribute("Title") or uid)
                return makeAction(desc, uid, function()
                    local okPut, putCode = putDownModel(box, positionOf(box), idx.objects, idx.lot)
                    if okPut then
                        return true, desc
                    end
                    return false, "Put down failed: " .. tostring(putCode or "?"), uid
                end)
            end
        end

        if buildBolt:get_value() then
            local bayEntry = findFreeBay(idx)
            local rack = bayEntry and findLooseRack(idx, now) or nil
            if bayEntry and rack then
                local ruid = uidOf(rack)
                local fit = bayFitCFrame(bayEntry, rack)
                local desc = "Bolt rack " .. ruid .. " into bay " .. bayEntry.name
                return makeAction(desc, ruid, function()
                    if fit and rack:GetAttribute("State") ~= "Held" then
                        if not moveNear(rack) then
                            return false, "Waiting for character."
                        end
                        local okTake, takeCode, takeText = partIntent("Take", ruid)
                        if not okTake then
                            return false, "Take rack failed: " .. tostring(takeCode or takeText or "?"), ruid
                        end
                    end
                    if not fit or not moveNear(fit.Position) then
                        putDownModel(rack, positionOf(rack), idx.objects, idx.lot)
                        return false, "Waiting for character."
                    end
                    local okPut, putCode, putText = partIntent("PutDown", ruid, fit, nil)
                    if okPut then
                        return true, desc
                    end
                    putDownModel(rack, fit.Position, idx.objects, idx.lot)
                    return false, "Bolt failed: " .. tostring(putCode or putText or "?"), ruid
                end)
            end
        end

        if buildUnrack:get_value() and #idx.rackedBare > 0 then
            local looseBuiltWaiting = false
            for _, node in ipairs(idx.nodes) do
                local on = node:GetAttribute("On")
                local parent = on and idx.byUid[on]
                if
                    not (parent and parent:GetAttribute("Kind") == "Rack")
                    and build.nodeBuilt(nodeSockets(node))
                then
                    looseBuiltWaiting = true
                    break
                end
            end
            for _, node in ipairs(idx.rackedBare) do
                local nuid = uidOf(node)
                if not blocked(nuid, now) then
                    local canFinish = false
                    if buildComplete:get_value() then
                        for _, socket in ipairs(nodeSockets(node)) do
                            if build.requiredEmpty(socket) and findStockForSocket(idx, socket, now) then
                                canFinish = true
                                break
                            end
                        end
                    end
                    if canFinish or (looseBuiltWaiting and idx.freeRails == 0) then
                        local rackUid = node:GetAttribute("On")
                        local desc = "Unrack bare node " .. nuid .. " to finish it"
                        return makeAction(desc, nuid, function()
                            if not moveNear(node) then
                                return false, "Waiting for character."
                            end
                            local okTake, takeCode, takeText = partIntent("Take", nuid)
                            if not okTake then
                                return false, "Unrack failed: " .. tostring(takeCode or takeText or "?"), rackUid or nuid
                            end
                            local okPut, putCode = putDownModel(node, positionOf(node), idx.objects, idx.lot)
                            if not okPut then
                                return false, "Put down unracked node failed: " .. tostring(putCode or "?"), nuid
                            end
                            return true, desc
                        end)
                    end
                end
            end
        end

        if buildOpen:get_value() then
            local box = findClosedBox(idx, false, now) or findClosedBox(idx, true, now)
            if box then
                local uid = uidOf(box)
                local desc = "Open " .. tostring(box:GetAttribute("Title") or uid)
                return makeAction(desc, uid, function()
                    if not moveNear(box) then
                        return false, "Waiting for character."
                    end
                    local ok, code, text = partIntent("OpenBox", uid)
                    if ok then
                        return true, desc
                    end
                    return false, "Open failed: " .. tostring(code or text or "?"), uid
                end)
            end
        end

        if buildInstall:get_value() and #idx.stock > 0 then
            local count = #idx.nodes
            local checked = 0
            while checked < math.min(count, 12) do
                nodeCursor = nodeCursor % math.max(count, 1) + 1
                checked += 1
                local node = idx.nodes[nodeCursor]
                local nuid = uidOf(node)
                if not blocked(nuid, now) and not enclosed(nuid, idx) and node:GetAttribute("State") ~= "Held" then
                    local on = node:GetAttribute("On")
                    local parent = on and idx.byUid[on]
                    local racked = parent and parent:GetAttribute("Kind") == "Rack"
                    local orderedSockets = nodeSockets(node)
                    if buildComplete:get_value() then
                        local required, optional = {}, {}
                        for _, socket in ipairs(orderedSockets) do
                            if build.requiredEmpty(socket) then
                                required[#required + 1] = socket
                            else
                                optional[#optional + 1] = socket
                            end
                        end
                        orderedSockets = required
                        for _, socket in ipairs(optional) do
                            orderedSockets[#orderedSockets + 1] = socket
                        end
                    end
                    for _, socket in ipairs(orderedSockets) do
                        if not socket.Part and (not racked or socket.HotSwap == true) then
                            local stock = findStockForSocket(idx, socket, now)
                            if stock then
                                local item = stock.model
                                local itemUid = stock.uid
                                local socketPath = socket.Path
                                local itemName = tostring(stock.def.Name or stock.def.Id or itemUid)
                                local desc = "Install " .. itemName .. " into " .. nuid .. " · " .. tostring(socketPath)
                                return makeAction(desc, itemUid, function()
                                    if not moveNear(item) then
                                        return false, "Waiting for character."
                                    end
                                    local okTake, takeCode, takeText = partIntent("Take", itemUid)
                                    if not okTake then
                                        return false, "Take failed: " .. tostring(takeCode or takeText or "?"), itemUid
                                    end
                                    if not moveNear(node) then
                                        putDownModel(item, positionOf(node), idx.objects, idx.lot)
                                        return false, "Waiting for character."
                                    end
                                    local okSeat, seatCode, seatText = partIntent("Seat", itemUid, nuid, socketPath)
                                    if not okSeat then
                                        putDownModel(item, positionOf(node), idx.objects, idx.lot)
                                        return false, "Seat failed: " .. tostring(seatCode or seatText or "?"), itemUid
                                    end
                                    return true, desc
                                end)
                            end
                        end
                    end
                end
            end
        end

        if buildRack:get_value() then
            for _, node in ipairs(idx.nodes) do
                local nuid = uidOf(node)
                local on = node:GetAttribute("On")
                local parent = on and idx.byUid[on]
                local racked = parent and parent:GetAttribute("Kind") == "Rack"
                if
                    not racked
                    and not idx.cover[nuid]
                    and not enclosed(nuid, idx)
                    and not blocked(nuid, now)
                then
                    local accessible = true
                    if parent and parent:GetAttribute("Kind") == "Box" then
                        accessible = parent:GetAttribute("Open") ~= false
                            and parent:GetAttribute("State") ~= "Held"
                            and not blocked(uidOf(parent), now)
                    end
                    local nodeDef = accessible and partDef(node:GetAttribute("PartId")) or nil
                    if nodeDef and not build.nodeBuilt(nodeSockets(node)) then
                        nodeDef = nil
                    end
                    if nodeDef and buildPowerGuard:get_value() then
                        local capacity = tonumber(player:GetAttribute("SiteCapacity"))
                        local used = tonumber(player:GetAttribute("SiteWatts"))
                        if not build.powerFits(capacity, used, nodeDraw(node), powerMargin:get_value()) then
                            nodeDef = nil
                        end
                    end
                    if nodeDef then
                        local function findRack(liquid)
                            for _, rack in ipairs(idx.racks) do
                                local ruid = uidOf(rack)
                                local rackDef = partDef(rack:GetAttribute("PartId"))
                                local rail = rackDef and build.rackFreeRail(idx.occupied[ruid], rackDef.Rails)
                                if
                                    rackDef
                                    and (rackDef.Liquid == true) == liquid
                                    and rail
                                    and not blocked(ruid, now)
                                    and rack:GetAttribute("State") ~= "Held"
                                    and build.rackAccepts(nodeDef, rackDef, rack:GetAttribute("Bolted") == true)
                                then
                                    return rack, rackDef, rail
                                end
                            end
                        end
                        local liquid = nodeDef.Liquid == true
                        local rack, _, rail = findRack(liquid)
                        if not rack then
                            rack, _, rail = findRack(not liquid)
                        end
                        if rack then
                            local ruid = uidOf(rack)
                            local isHeld = node:GetAttribute("State") == "Held"
                            local desc = "Rack "
                                .. tostring(nodeDef.Name or nodeDef.Id or nuid)
                                .. " into "
                                .. tostring(rack:GetAttribute("Bay") or ruid)
                                .. " rail "
                                .. rail
                            return makeAction(desc, nuid, function()
                                if not isHeld then
                                    if not moveNear(node) then
                                        return false, "Waiting for character."
                                    end
                                    local okTake, takeCode, takeText = partIntent("Take", nuid)
                                    if not okTake then
                                        return false, "Take node failed: " .. tostring(takeCode or takeText or "?"), nuid
                                    end
                                end
                                if not moveNear(rack) then
                                    putDownModel(node, positionOf(rack), idx.objects, idx.lot)
                                    return false, "Waiting for character."
                                end
                                local okRack, rackCode, rackText = partIntent("Rack", nuid, ruid, rail)
                                if not okRack then
                                    putDownModel(node, positionOf(rack), idx.objects, idx.lot)
                                    return false, "Rack failed: " .. tostring(rackCode or rackText or "?"), ruid
                                end
                                return true, desc
                            end)
                        end
                    end
                end
            end
        end

        if buildCables:get_value() then
            local function cableAction(box, source, sourcePort, target, targetPorts, desc)
                return makeAction(desc, uidOf(target), function()
                    return doCable(box, source, sourcePort, target, targetPorts, desc, idx.objects, idx.lot)
                end)
            end

            for pass = 1, 2 do
                for _, rack in ipairs(idx.racks) do
                    local ruid = uidOf(rack)
                    local hasNodes = #(idx.rackNodes[ruid] or {}) > 0
                    if
                        (pass == 1) == hasNodes
                        and not blocked(ruid, now)
                        and rack:GetAttribute("Bolted") == true
                        and rack:GetAttribute("PduLive") ~= true
                    then
                        local att = portAttachment(rack, "PduIn")
                        if att then
                            local source = nearestSource(idx, "power", att.WorldPosition, 8)
                            local box = source and findLeadBox(idx, "RackCord", att.WorldPosition, now)
                            if source and box then
                                local desc = "Power " .. tostring(rack:GetAttribute("Bay") or ruid)
                                local action = cableAction(
                                    box,
                                    source,
                                    source.port,
                                    rack,
                                    build.portCandidates("PduIn"),
                                    desc
                                )
                                if action then
                                    return action
                                end
                            end
                        end
                    end
                end
            end

            for pass = 1, 2 do
                for _, rack in ipairs(idx.racks) do
                    local ruid = uidOf(rack)
                    local hasNodes = #(idx.rackNodes[ruid] or {}) > 0
                    if
                        (pass == 1) == hasNodes
                        and not blocked(ruid, now)
                        and rack:GetAttribute("Bolted") == true
                        and rack:GetAttribute("Uplinked") ~= true
                    then
                        local att = portAttachment(rack, "Up1")
                        if att then
                            local source = nearestSource(idx, "net", att.WorldPosition, 24)
                            local box = source and findLeadBox(idx, "NetLeadLong", att.WorldPosition, now)
                            if source and box then
                                local desc = "Uplink " .. tostring(rack:GetAttribute("Bay") or ruid)
                                local action = cableAction(
                                    box,
                                    source,
                                    source.port,
                                    rack,
                                    build.portCandidates("Up1"),
                                    desc
                                )
                                if action then
                                    return action
                                end
                            end
                        end
                    end
                end
            end

            for _, rack in ipairs(idx.racks) do
                local ruid = uidOf(rack)
                local rackDef = partDef(rack:GetAttribute("PartId"))
                if
                    rackDef
                    and rackDef.Liquid
                    and not blocked(ruid, now)
                    and rack:GetAttribute("Bolted") == true
                    and rack:GetAttribute("CoolantLive") ~= true
                then
                    local att = portAttachment(rack, "CoolIn")
                    if att then
                        local source = nearestSource(idx, "coolant", att.WorldPosition, 5)
                        local box = source and findLeadBox(idx, "CoolantHose", att.WorldPosition, now)
                        if source and box then
                            local desc = "Coolant " .. tostring(rack:GetAttribute("Bay") or ruid)
                            local action = cableAction(
                                box,
                                source,
                                source.port,
                                rack,
                                build.portCandidates("CoolIn"),
                                desc
                            )
                            if action then
                                return action
                            end
                        end
                    end
                end
            end

            for _, node in ipairs(idx.nodes) do
                local nuid = uidOf(node)
                local on = node:GetAttribute("On")
                local parent = on and idx.byUid[on]
                local rack = parent and parent:GetAttribute("Kind") == "Rack" and parent or nil
                if rack and not blocked(nuid, now) and not blocked(uidOf(rack), now) then
                    local rail = node:GetAttribute("Rail")
                    if type(rail) == "number" then
                        if portAttachment(node, "Power") then
                            local rackPort = "Pdu" .. rail
                            local rackAtt = portAttachment(rack, rackPort)
                            if rackAtt then
                                local box = findLeadBox(idx, "PatchPower", rackAtt.WorldPosition, now)
                                if box then
                                    local desc = "Patch power " .. nuid .. " · " .. rackPort
                                    local action = cableAction(
                                        box,
                                        { host = rack, port = rackPort, pos = rackAtt.WorldPosition },
                                        rackPort,
                                        node,
                                        build.portCandidates("Power"),
                                        desc
                                    )
                                    if action then
                                        return action
                                    end
                                end
                            end
                        end
                        if portAttachment(node, "Net") then
                            local rackPort = "Net" .. rail
                            local rackAtt = portAttachment(rack, rackPort)
                            if rackAtt then
                                local box = findLeadBox(idx, "PatchNet", rackAtt.WorldPosition, now)
                                if box then
                                    local desc = "Patch net " .. nuid .. " · " .. rackPort
                                    local action = cableAction(
                                        box,
                                        { host = rack, port = rackPort, pos = rackAtt.WorldPosition },
                                        rackPort,
                                        node,
                                        build.portCandidates("Net"),
                                        desc
                                    )
                                    if action then
                                        return action
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end

        if buildOpen:get_value() then
            local pallet = findEmptyPallet(idx, now) or findFlattenable(idx, now)
            if pallet then
                local uid = uidOf(pallet)
                local desc = "Flatten empty box " .. uid
                return makeAction(desc, uid, function()
                    if not moveNear(pallet) then
                        return false, "Waiting for character."
                    end
                    local ok, code, text = partIntent("Flatten", uid)
                    if ok then
                        return true, desc
                    end
                    return false, "Flatten failed: " .. tostring(code or text or "?"), uid
                end)
            end
        end

        if buildRecycle:get_value() then
            local box = findRecyclable(idx, now)
            local binPos = box and recycleBinPos(idx) or nil
            if box and binPos then
                local uid = uidOf(box)
                local desc = "Recycle empty box " .. uid
                return makeAction(desc, uid, function()
                    if not moveNear(box) then
                        return false, "Waiting for character."
                    end
                    local okTake, takeCode, takeText = partIntent("Take", uid)
                    if not okTake then
                        return false, "Take box failed: " .. tostring(takeCode or takeText or "?"), uid
                    end
                    if not moveNear(binPos) then
                        putDownModel(box, positionOf(box), idx.objects, idx.lot)
                        return false, "Waiting for character."
                    end
                    local okRecycle, recycleCode, recycleText = partIntent("Recycle")
                    if okRecycle then
                        return true, desc
                    end
                    putDownModel(box, binPos, idx.objects, idx.lot)
                    return false, "Recycle failed: " .. tostring(recycleCode or recycleText or "?"), uid
                end)
            end
        end

        if buildSellBare:get_value() and Economy and type(Economy.SellPriceOf) == "function" then
            local binPos = recycleBinPos(idx)
            if binPos then
                for _, node in ipairs(idx.nodes) do
                    local nuid = uidOf(node)
                    local partId = node:GetAttribute("PartId")
                    local okPrice, price = pcall(Economy.SellPriceOf, { partId })
                    local info = {
                        Kind = node:GetAttribute("Kind"),
                        built = build.nodeBuilt(nodeSockets(node)),
                        racked = false,
                        sellPrice = okPrice and price or 0,
                    }
                    local on = node:GetAttribute("On")
                    local parent = on and idx.byUid[on]
                    info.racked = parent ~= nil and parent:GetAttribute("Kind") == "Rack"
                    local canFinish = false
                    if buildComplete:get_value() and not info.built then
                        for _, socket in ipairs(nodeSockets(node)) do
                            if build.requiredEmpty(socket) and findStockForSocket(idx, socket, now) then
                                canFinish = true
                                break
                            end
                        end
                    end
                    if
                        build.sellableBare(info)
                        and on == nil
                        and node:GetAttribute("State") == "Loose"
                        and not idx.cover[nuid]
                        and not enclosed(nuid, idx)
                        and not blocked(nuid, now)
                        and not canFinish
                    then
                        local desc = "Sell bare node " .. nuid .. " · " .. money(price)
                        return makeAction(desc, nuid, function()
                            if not moveNear(node) then
                                return false, "Waiting for character."
                            end
                            local okTake, takeCode, takeText = partIntent("Take", nuid)
                            if not okTake then
                                return false, "Take node failed: " .. tostring(takeCode or takeText or "?"), nuid
                            end
                            if not moveNear(binPos) then
                                putDownModel(node, positionOf(node), idx.objects, idx.lot)
                                return false, "Waiting for character."
                            end
                            local okRecycle, recycleCode, recycleText = partIntent("Recycle")
                            if okRecycle then
                                return true, desc
                            end
                            putDownModel(node, binPos, idx.objects, idx.lot)
                            return false, "Sell failed: " .. tostring(recycleCode or recycleText or "?"), nuid
                        end)
                    end
                end
            end
        end
    end

    autoBuildTick = function(now, cashNow)
        if not buildOn:get_value() then
            if wasOn then
                wasOn = false
                if not busy then
                    setStatus("Off")
                end
            end
            return
        end
        if not wasOn then
            wasOn = true
            retryAt = 0
        end
        if busy then
            return
        end
        if now < retryAt then
            setStatus((notice or "Waiting") .. " · retry in " .. math.max(1, math.ceil(retryAt - now)) .. "s")
            return
        end
        local lot = ownedLot()
        if not lot then
            setStatus("Waiting for owned lot.")
            return
        end
        local idx = scanLot(lot)
        if not idx then
            setStatus("Waiting for lot objects.")
            return
        end
        if buildRestock:get_value() and not restockBusy and now >= restockRetryAt then
            local spec, restockError = restockDecision(idx, cashNow)
            if restockError then
                setStatus(restockError)
            elseif spec then
                restockBusy = true
                local desc = "Restock " .. tostring(spec.item.Name or spec.id) .. " ×" .. spec.qty
                setStatus(desc .. "…")
                task.spawn(function()
                    local ok, accepted, payload, message = invoke("RF/ShopIntent", "Buy", spec.id, spec.qty)
                    restockBusy = false
                    restockRetryAt = time() + 8
                    if not running then
                        return
                    end
                    if ok then
                        setStatus(desc .. " · ordered")
                    else
                        setStatus("Restock failed: " .. tostring(accepted or payload or message or "?"))
                    end
                end)
                return
            end
        end
        local action = chooseBuildAction(idx, now)
        if not action then
            local bare = #idx.rackedBare
            local freeBayCount = #idx.bayParts
            for _ in pairs(idx.bayUsed) do
                freeBayCount -= 1
            end
            local extra = ""
            if bare > 0 then
                extra ..= " · " .. bare .. " racked bare"
            end
            if #idx.looseRacks > 0 and freeBayCount <= 0 then
                extra ..= " · no free bay for " .. #idx.looseRacks .. " loose rack(s)"
            end
            setStatus("Idle · nothing to build." .. extra)
            return
        end
        busy = true
        setStatus(action.text)
        task.spawn(function()
            local ok, success, message, blockUid = pcall(action.run)
            if not running then
                busy = false
                return
            end
            busy = false
            local current = time()
            if ok and success then
                setStatus(type(message) == "string" and message or action.text)
                retryAt = current + 0.2
                return
            end
            local text = ok and type(message) == "string" and message or tostring(success)
            setStatus(text)
            retryAt = current + 1
            local key = blockUid or action.blockUid
            if key then
                blockedUntil[key] = current + 10
            end
        end)
    end

    autoTrainTick = function(now)
        if not autoTrain:get_value() then
            if pausedByUs then
                pausedByUs = false
            end
            return
        end
        if trainBusy or now < trainRetryAt then
            return
        end
        local actionVerb = build.trainAction(latestTrain, pausedByUs)
        if not actionVerb then
            put(trainStatus, "Idle · " .. tostring(latestTrain.phase or "Waiting"))
            return
        end
        trainBusy = true
        put(trainStatus, actionVerb == "Start" and "Starting run…" or actionVerb == "Pause" and "Pausing (heat)…" or "Resuming…")
        task.spawn(function()
            local ok, a, b
            if actionVerb == "Start" then
                ok, a, b = invoke("RF/TrainingIntent", "StartRun")
            elseif actionVerb == "Pause" then
                ok, a, b = invoke("RF/TrainingIntent", "PauseRun", true)
            else
                ok, a, b = invoke("RF/TrainingIntent", "PauseRun", false)
            end
            trainBusy = false
            trainRetryAt = time() + 10
            if not running then
                return
            end
            if ok then
                if actionVerb == "Pause" then
                    pausedByUs = true
                elseif actionVerb == "Resume" then
                    pausedByUs = false
                end
                put(trainStatus, actionVerb .. " · sent")
            else
                if actionVerb == "Resume" then
                    pausedByUs = false
                end
                put(trainStatus, actionVerb .. " failed: " .. tostring(a or b or "?"))
            end
        end)
    end

    autoPremiseTick = function(cash, now)
        if not autoPremise:get_value() then
            return
        end
        if premiseBusy or now < premiseRetryAt then
            return
        end
        if not Moving then
            put(premiseStatus, "Moving module unavailable.")
            return
        end
        local lot = ownedLot()
        local current = lot and lot:GetAttribute("Premises") or player:GetAttribute("CratePremises")
        local okNext, nextTier = pcall(Moving.Next, current)
        if not okNext or type(nextTier) ~= "string" or nextTier == "" then
            put(premiseStatus, "Max buyable premises (" .. tostring(current or "?") .. "; DesertHall via training).")
            return
        end
        local okPrice, price = pcall(Moving.Price, nextTier)
        if not okPrice or type(price) ~= "number" then
            put(premiseStatus, "No price for " .. nextTier .. ".")
            return
        end
        local reserve = order.reserve(premiseReserve:get_value())
        if not reserve or reserve < 0 then
            put(premiseStatus, "Invalid premises reserve.")
            return
        end
        local okCan, canBuy, canCode = pcall(Moving.CanBuy, nextTier, {
            Loaded = player:GetAttribute("DataLoaded") == true,
            HasTemplate = true,
            Tier = current,
            Cash = cash or 0,
            RunPhase = player:GetAttribute("TrainPhase") or "",
            ContractorJob = player:GetAttribute("ContractorJob"),
        })
        if okCan and canBuy ~= true and canBuy ~= nil then
            put(premiseStatus, "Blocked: " .. tostring(canCode or canBuy))
            premiseRetryAt = now + 15
            return
        end
        if not build.premiseBuy(current, nextTier, price, cash, reserve) then
            put(premiseStatus, "Saving for " .. nextTier .. " · " .. money(price) .. " (+ reserve).")
            return
        end
        premiseBusy = true
        put(premiseStatus, "Buying " .. nextTier .. "…")
        task.spawn(function()
            local ok, a, b = invoke("RF/PremisesIntent", "Buy", nextTier)
            premiseBusy = false
            premiseRetryAt = time() + 15
            if not running then
                return
            end
            if ok then
                put(premiseStatus, "Bought · " .. nextTier)
            else
                put(premiseStatus, "Buy failed: " .. tostring(a or b or "?"))
            end
        end)
    end

    local function findPanel(lot)
        if panelCache.lot == lot and panelCache.panel and panelCache.panel.Parent then
            return panelCache.panel, panelCache.handles
        end
        local building = lot:FindFirstChild("Building")
        local panel, handles = nil, {}
        if building then
            for _, model in ipairs(building:GetDescendants()) do
                if
                    model:IsA("Model")
                    and model:GetAttribute("Kind") == "Panel"
                    and model:GetAttribute("Owner") == player.UserId
                    and type(model:GetAttribute("Circuits")) == "number"
                then
                    panel = model
                    break
                end
            end
            if panel then
                for _, part in ipairs(panel:GetDescendants()) do
                    local circuit = part:GetAttribute("Circuit")
                    if part:IsA("BasePart") and type(circuit) == "number" then
                        handles[circuit] = part
                    end
                end
            end
        end
        panelCache = { lot = lot, panel = panel, handles = handles }
        return panel, handles
    end

    autoBreakerTick = function(now)
        if not autoBreaker:get_value() or breakerBusy or now < breakerRetryAt then
            return
        end
        local lot = ownedLot()
        if not lot then
            return
        end
        local panel, handles = findPanel(lot)
        if not panel then
            return
        end
        local circuits = math.floor(tonumber(panel:GetAttribute("Circuits")) or 0)
        local list = {}
        for id = 1, circuits do
            local attrName = "Breaker" .. id
            if panel:GetAttribute(attrName .. "On") == false then
                local labelText = panel:GetAttribute(attrName .. "Label") or ""
                list[#list + 1] = { id = id, on = false, label = labelText }
            end
        end
        local offId = build.nextOffBreaker(list)
        if not offId then
            return
        end
        local handle = handles[offId]
        breakerBusy = true
        put(breakerStatus, "Resetting #" .. offId .. "…")
        task.spawn(function()
            local okReset, codeText = false, "No handle"
            if handle and moveNear(handle) then
                task.wait(0.5)
                local ok, a, b = invoke("RF/BreakerIntent", offId, true)
                okReset = ok
                codeText = tostring(a or b or "?")
            end
            breakerBusy = false
            breakerRetryAt = time() + 4
            if not running then
                return
            end
            if okReset then
                put(breakerStatus, "Reset #" .. offId)
            else
                put(breakerStatus, "Reset #" .. offId .. " failed: " .. codeText)
            end
        end)
    end

    autoFullTick = function()
        if not fullAuto:get_value() then
            return
        end
        local gui = getgenv().nsmwGuiRef
        local byFlag = gui and gui._byFlag
        if not byFlag then
            return
        end
        for _, flagName in ipairs({
            "AutoBuild",
            "BuildRestock",
            "AutoTraining",
            "AutoPremise",
            "AutoBreakerReset",
            "AutoDeal",
            "BuildBolt",
            "BuildComplete",
            "BuildUnrack",
            "BuildRecycle",
        }) do
            local target = byFlag[flagName]
            if target and not target:get_value() then
                target:set_value(true, true)
            end
        end
    end

    local dealBusy, dealRetryAt, dealInitTried = false, 0, false
    local dealCache = { replica = nil, model = nil, hasPass = nil }
    local function initDeals()
        if dealInitTried then
            return
        end
        dealInitTried = true
        task.spawn(function()
            local stateManager
            for _, inst in ipairs(player.PlayerScripts:GetDescendants()) do
                if inst.Name == "StateManager" and inst:IsA("ModuleScript") then
                    local okMod, mod = pcall(require, inst)
                    if okMod and type(mod) == "table" then
                        stateManager = mod
                        break
                    end
                end
            end
            local dataController = stateManager and stateManager.DataController
            if dataController and type(dataController.WaitForLocalData) == "function" then
                local okRep, rep = pcall(dataController.WaitForLocalData, dataController)
                if okRep and type(rep) == "table" then
                    dealCache.replica = rep
                end
            end
            for _, inst in ipairs(player.PlayerScripts:GetDescendants()) do
                if inst.Name == "Model" and inst.Parent and inst.Parent.Name == "Postbox" and inst:IsA("ModuleScript") then
                    local okMod, mod = pcall(require, inst)
                    if okMod and type(mod) == "table" then
                        dealCache.model = mod
                        break
                    end
                end
            end
            local okPasses, Passes = pcall(function()
                return require(game:GetService("ReplicatedStorage").Shared.Passes)
            end)
            local okDeals, DealsMod = pcall(function()
                return require(game:GetService("ReplicatedStorage").Balancing.Core.Deals)
            end)
            if okPasses and type(Passes) == "table" and type(Passes.Owns) == "function" and okDeals then
                local passName = type(DealsMod) == "table" and DealsMod.Slots and DealsMod.Slots.PassName or nil
                if passName then
                    local okOwns, owns = pcall(Passes.Owns, player, passName)
                    dealCache.hasPass = okOwns and owns == true or false
                end
            end
            if dealCache.hasPass == nil then
                dealCache.hasPass = false
            end
        end)
    end

    autoDealTick = function(now)
        if not autoDeal:get_value() then
            return
        end
        initDeals()
        if dealBusy or now < dealRetryAt then
            return
        end
        local rep, model = dealCache.replica, dealCache.model
        if not rep or not model or type(model.Read) ~= "function" then
            put(dealStatus, "Waiting for deal data…")
            dealRetryAt = now + 10
            return
        end
        local data = rep.Data
        if type(data) ~= "table" or type(data.Deals) ~= "table" then
            put(dealStatus, "Waiting for deal data…")
            dealRetryAt = now + 10
            return
        end
        if player:GetAttribute("DealsOn") ~= true then
            put(dealStatus, "Deals off in game.")
            dealRetryAt = now + 15
            return
        end
        local okView, view = pcall(model.Read, {
            Deals = data.Deals,
            Now = os.time(),
            Gen = player:GetAttribute("Gen"),
            Grade = player:GetAttribute("Grade") or (type(data.Training) == "table" and data.Training.Grade),
            Training = data.Training,
            Compute = tonumber(player:GetAttribute("SiteCompute")) or 0,
            Cap = tonumber(player:GetAttribute("DemandCap")),
            HasPass = dealCache.hasPass == true,
            PayFactor = player:GetAttribute("DealPayFactor"),
        })
        if not okView or type(view) ~= "table" then
            put(dealStatus, "Deal view unavailable.")
            dealRetryAt = now + 15
            return
        end
        local activeList = {}
        for _, deal in ipairs(view.Active or {}) do
            if type(deal) == "table" then
                activeList[#activeList + 1] = { id = deal.Id, done = deal.Done, work = deal.Work }
            end
        end
        local offerList = {}
        for _, entry in ipairs(view.Offers or {}) do
            if type(entry) == "table" and type(entry.Offer) == "table" then
                local quote = type(entry.Quote) == "table" and entry.Quote or {}
                offerList[#offerList + 1] = {
                    n = entry.Offer.N,
                    ok = entry.Ok == true,
                    picky = entry.Offer.Picky == true,
                    pays = quote.Pays,
                    seconds = quote.Seconds,
                    code = entry.Code,
                }
            end
        end
        local decision = build.dealAction(activeList, offerList)
        if not decision then
            local readyCount = tonumber(player:GetAttribute("DealsReady")) or 0
            put(dealStatus, "Idle · " .. #activeList .. " active · " .. readyCount .. " ready")
            dealRetryAt = now + 10
            return
        end
        dealBusy = true
        local desc = decision.verb == "Collect" and ("Collect deal " .. tostring(decision.arg)) or ("Sign deal · " .. money(decision.pays))
        put(dealStatus, desc .. "…")
        task.spawn(function()
            local ok, a, b = invoke("RF/DealIntent", decision.verb, decision.arg)
            dealBusy = false
            dealRetryAt = time() + 10
            if not running then
                return
            end
            if ok then
                put(dealStatus, desc .. " · done")
            else
                put(dealStatus, desc .. " failed: " .. tostring(a or b or "?"))
            end
        end)
    end
end

local overview = main:create_group("Overview", "left")
local balance = label(overview, "Cash")
local compute = label(overview, "Compute")
local efficiency = label(overview, "Compute per watt")
local electricity = main:create_group("Power", "left")
local usage = label(electricity, "Load")
local remaining = label(electricity, "Available power")
local warningHeadroom = label(electricity, "Headroom before warning")
local peak = label(electricity, "Peak load")
local session = main:create_group("Session", "right")
local elapsed = label(session, "Playtime")
local net = label(session, "Net cash change")
local rateLabel = label(session, "Average net change")
local gain = label(session, "Compute gained")
local start, cashStart, cashTime, tfStart, peakLoad
local activeRun, bestGrade, bestScore, runs, lastResult
local history, lastSample, peakCash, peakTF, peakWatts
local runFlags = {}
local function reset()
    start, cashStart, cashTime, tfStart, peakLoad = time(), nil, nil, nil, nil
    history, lastSample, peakCash, peakTF, peakWatts = {}, -math.huge, nil, nil, nil
    activeRun, bestGrade, bestScore, runs, lastResult = nil, nil, nil, {}, nil
    table.clear(runFlags)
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
local nextAction = label(run, "Next manual action")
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
local cashReserve = input(parts, "PlannerCashReserve", "Cash reserve", "0")
local cart = planner:create_group("Shopping list", "right")
local cost = label(cart, "Total cost")
local budget = label(cart, "Cash after purchase")
local spendingRoom = label(cart, "Cash above reserve after purchase")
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
        cashReserve:clear()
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
            local offline = title == "NO MACHINE ON" or not tf or tf <= 0
            if
                offline
                or activeRun.interrupted
                or tf ~= activeRun.tf
                or (score and (not activeRun.score or score < activeRun.score))
            then
                activeRun.start, activeRun.tf, activeRun.score, activeRun.percent = now, tf, score, pct
            end
            activeRun.interrupted = offline
            if not offline then
                rate, eta, eff = runStats(activeRun, now, score, pct, tf)
            end
        elseif line == "" or title == "NO MACHINE ON" then
            activeRun.interrupted = true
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
    end
    if name then
        runFlags.readyLine = nil
    elseif line:match("^Start the Gen") and runFlags.readyLine ~= line then
        runFlags.readyLine = line
        if nextReminder:get_value() then
            ui:notify({ type = "info", text = line })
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
        or line:match("^Start the Gen") and "Ready"
        or title == "RANK" and "Ready"
        or "Waiting"
    latestTrain = { phase = phase, line = line, title = title, clock = clock }
    put(nextAction, breakerOff and "Check breaker panel"
        or paused and "Check machine power"
        or slow ~= "" and "Check cooling"
        or title == "THE TEST" and "Open terminal and take test"
        or left and "Prepare for test in " .. clock
        or line:match("^Start the Gen") and line
        or percent == 100 and "Check terminal for next step"
        or percent and "Training in progress"
        or "Waiting for training HUD")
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
    if
        (left and (left > lead:get_value() or (runFlags.lastCountdown and left - runFlags.lastCountdown >= 5)))
        or (title ~= "" and title ~= "TEST IN")
    then
        runFlags.reminded = false
    end
    if left or title ~= "" then
        runFlags.lastCountdown = left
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
local function shoppingList(cash, tf, used, cap, p, w, t, count, keep, keepCash, warnAt, critAt)
    local b, draw, speed, extra =
        amount(priceB:get_value()), amount(wattsB:get_value()), amount(perfB:get_value()), qtyB:get_value()
    put(bestValue, compareRatio(t, p, speed, b))
    put(bestPower, compareRatio(t, w, speed, draw))
    local costAll = total(p, count, b, extra)
    local powerAll = total(w, count, draw, extra)
    local gainAll = total(t, count, speed, extra)
    local load = used and cap and powerAll and (used + powerAll) / cap * 100
    put(bill, "A × " .. count .. " + B × " .. extra .. " · " .. money(costAll))
    put(
        projection,
        fmt(tf and gainAll and tf + gainAll, " TF") .. " · " .. fmt(load, "% · ") .. status(load, warnAt, critAt)
    )
    local free = used and cap and cap - used
    local ready = keepCash and fits(cash, costAll, free, powerAll, keep, keepCash)
    if ready == nil then
        table.clear(planState)
        put(check, "Waiting for prices, watts, reserve or game HUD.")
        return
    end
    put(
        check,
        ready and "Fits · "
                .. money(cash - costAll - keepCash)
                .. " above reserve · "
                .. fmt(free - powerAll - keep, " W above reserve")
            or "Shortfall: "
                .. money(math.max(0, costAll - (cash - keepCash)))
                .. " · "
                .. fmt(math.max(0, powerAll + keep - free), " W")
    )
    local plan = table.concat({ costAll, powerAll, keep, keepCash }, ":")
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
    put(warningHeadroom, fmt(cap and cap * warnAt / 100 - used, " W"))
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
    local keepCash = cashReserve:get_value() == "" and 0 or amount(cashReserve:get_value())
    shoppingList(cash, tf, used, cap, p, w, t, count, keep, keepCash, warnAt, critAt)
    local totalCost = total(p, count, nil, 0)
    local nextLoad = w and cap and (used + w * count) / cap * 100
    local limit = keepCash and maxUnits(cash, p, cap and cap - used, w, keep, keepCash)
    put(cost, money(totalCost))
    put(budget, money(cash and totalCost and cash - totalCost))
    put(spendingRoom, money(cash and totalCost and keepCash and cash - totalCost - keepCash))
    put(maxQty, fmt(limit))
    put(futureTF, fmt(tf and t and tf + t * count, " TF"))
    put(futurePower, nextLoad and fmt(nextLoad, "% · ") .. status(nextLoad, warnAt, critAt) or "—")
    put(
        value,
        fmt(t and w and w > 0 and t / w or nil, " TF/W") .. " · " .. fmt(t and p and p > 0 and t / p or nil, " TF/$")
    )
    put(
        advice,
        (not limit or not totalCost) and "Need cash, power, positive price, valid watts and reserves."
            or cash - keepCash < totalCost and "Save another " .. money(totalCost - (cash - keepCash))
            or count > limit and "Reduce quantity or increase power capacity."
            or nextLoad >= warnAt and "Fits, but projected load is high."
            or "Within budget and power reserve."
    )
    updateBuildPlanner(cash, tf, used, cap)
    autoBuyTick(cash, now)
    autoBuildTick(now, cash)
    autoFullTick()
    autoTrainTick(now)
    autoPremiseTick(cash, now)
    autoBreakerTick(now)
    autoDealTick(now)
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
