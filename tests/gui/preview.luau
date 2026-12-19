local function danceScore(bar)
    local digits = tostring(bar * 5420):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (digits:gsub("^,", ""))
end

local function filterEmotes(names, owned, slots, filter, query)
    local q = query:lower():match("^%s*(.-)%s*$")
    local matches = {}
    for id, name in ipairs(names) do
        if filter == "Owned" and not owned[id] then
            continue
        end
        if filter == "Equipped" and not table.find(slots, id) then
            continue
        end
        if name:lower():find(q, 1, true) then
            table.insert(matches, id)
        end
    end
    return matches
end

-- Standalone check: luau tests/gui/preview.luau
if not game then
    assert(danceScore(0) == "0" and danceScore(64) == "346,880" and danceScore(192) == "1,040,640")
    local names, owned, slots = { "Air Guitar", "Wave", "Dance [2]" }, { [2] = true }, { 3, 0, 1 }
    assert(filterEmotes(names, owned, slots, "All", "  wAvE ")[1] == 2)
    assert(#filterEmotes(names, owned, slots, "Owned", "Dance") == 0)
    assert(filterEmotes(names, owned, slots, "Equipped", "[")[1] == 3)
    assert(#filterEmotes(names, owned, slots, "Equipped", "") == 2)
    return
end

-- Prefer the edited file when available, even on repeat runs.
local Library = getgenv and getgenv().nsmwTestUiLib
if readfile and isfile and isfile("tests/gui/library.luau") then
    local fn, err = loadstring(readfile("tests/gui/library.luau"))
    assert(fn, "Failed to load tests/gui/library.luau: " .. tostring(err))
    Library = fn()
end
assert(Library, "Run tests/gui/library.luau first.")

local ui = Library.new({
    title = "natsumiworld. · GUI Preview",
    config_path = "NSMW_UI/preview_config.json",
    intro_duration = 10,
    on_ready = function(panel)
        panel:notify({ type = "success", text = "GUI preview loaded", duration = 2.5 })
    end,
})

local main = ui:create_tab("Preview", "file:panels", "General")
local controls = main:create_group("Notification preview", "left")
local enabled = controls:create_toggle("Preview_Enabled", {
    title = "Notification preview",
    default = true,
    keybind = false,
    description = "Turn sample notifications on or off.",
})
local message = controls:create_textbox("Preview_Message", {
    title = "Message",
    placeholder = "Type a message",
    default = "Welcome back!",
})
local duration = controls:create_slider("Preview_Duration", {
    title = "Duration",
    minimum = 1,
    maximum = 8,
    increment = 0.5,
    default = 3,
    suffix = "s",
})
local category = controls:create_dropdown("Preview_Category", {
    title = "Title",
    options = { "natsumiworld.", "Update", "Reminder", "Session" },
})
local kind = controls:create_dropdown("Preview_Type", {
    title = "Type",
    options = { "Info", "Success", "Warning", "Error" },
})
local function send()
    if not enabled:get_value() then
        return
    end
    ui:notify({
        title = category:get_value(),
        type = kind:get_value(),
        text = message:get_value(),
        duration = duration:get_value(),
    })
end
controls:create_button({ title = "Test notification", icon = "send", button_text = "Send", callback = send })
controls:create_keybind("Preview_SendKey", { title = "Send shortcut", callback = send })

local details = main:create_group("Preview settings", "right")
local hint =
    details:create_label({ title = "Appearance", text = "Open Settings to compare themes, accents and row density." })
details:create_toggle("Preview_Hints", {
    title = "Show appearance tip",
    default = true,
    callback = function(on)
        hint:set_visible(on)
    end,
})
details:create_label({ title = "Favorites", text = "Open Search and select the star beside a control to pin it." })

local hudTab = ui:create_tab("HUD", "monitor", "General")
local touch = game:GetService("UserInputService").TouchEnabled
local right = Enum.TextXAlignment.Right
local function hudControls(title, side, icon, hud)
    local group = hudTab:create_group(title, side, icon)
    group:create_toggle("Preview_" .. title .. "HUD", {
        title = title,
        default = true,
        keybind = false,
        callback = function(on)
            hud:set_visible(on)
        end,
    })
    group:create_button({
        title = "HUD position",
        icon = "replay",
        button_text = "Reset",
        callback = function()
            hud:reset()
        end,
    })
    return group
end

-- Independent sample readings. No game scripts or polling required.
do
    local hud = ui:create_hud({
        name = "DemonologyHUD",
        dock = "top",
        width = 252,
        height = 66,
        detail_width = 332,
        detail_height = touch and 132 or 66,
    })
    local group = hudControls("Demonology", "left", "crosshair", hud)
    local head, detail = hud.head, hud.detail
    ui:inline_icon(head, "crosshair", 18).Position = UDim2.fromOffset(11, 19)
    local state = hud:label(head, "", 35, 9, 78, 15, nil, true)
    local distance = hud:label(head, "", 113, 9, 43, 14, right, true)
    hud:label(head, "−1.8°C", 158, 9, 50, 13, right)
    hud:label(head, "Kitchen · Hallway", 12, 31, 135, 13)
    hud:label(head, "Fuse on", 150, 31, 58, 13, right)
    local proximity = hud:meter(head, 12, 54, 228)
    local meters, hunting = 16, false
    local function update()
        distance.Text = meters .. " m"
        hud:status(
            state,
            hunting and "Hunting" or meters < 22 and "Nearby" or "Safe",
            hunting and "error" or meters < 22 and "warning" or "success"
        )
        proximity(1 - meters / 45)
    end
    local range = group:create_slider("Preview_Distance", {
        title = "Ghost distance",
        default = meters,
        minimum = 0,
        maximum = 45,
        increment = 1,
        suffix = " m",
        callback = function(v)
            meters = v
            update()
        end,
    })
    local hunt = group:create_toggle("Preview_Hunt", {
        title = "Hunting",
        default = false,
        keybind = false,
        callback = function(v)
            hunting = v
            update()
        end,
    })
    meters, hunting = range:get_value(), hunt:get_value()
    update()
    local evidence = hud:label(detail, "", 12, touch and 106 or 37, 130, 13, nil, true)
    hud:label(detail, "Energy 86  ·  Stamina 72", 145, touch and 106 or 37, 175, 12, right)
    local total = 0
    for i, name in ipairs({ "EMF", "Box", "Book", "Frz", "Orb", "Prt", "Lsr", "Wth" }) do
        local chip = Instance.new("TextButton")
        chip.Name, chip.Text, chip.Parent = "Evidence" .. i, name, detail
        ui:style_inline(chip)
        local cols = touch and 4 or 8
        local step = 312 / cols
        chip.TextSize = touch and 13 or 11
        chip.Size = UDim2.fromOffset(step - 4, touch and 44 or 24)
        chip.Position = UDim2.fromOffset(12 + (i - 1) % cols * step, 9 + math.floor((i - 1) / cols) * 48)
        local selected = false
        local function toggle()
            selected = not selected
            total += selected and 1 or -1
            ui:select_inline(chip, selected)
            evidence.Text = total .. " / 8 evidence"
        end
        if i == 1 or i == 4 then
            toggle()
        end
        chip.Activated:Connect(toggle)
    end
    group:create_label({
        title = "Sample readings",
        text = "Tap evidence on the top bar to mark it. Drag the summary to move it.",
    })
end

do
    local hud = ui:create_hud({ name = "CursedHUD", width = 254, height = 44, detail_height = 176 })
    local group = hudControls("Cursed Blade", "right", "layers", hud)
    local head, detail = hud.head, hud.detail
    ui:inline_icon(head, "layers", 18).Position = UDim2.fromOffset(11, 22)
    hud:label(head, "Cursed Blade", 35, 12, 100, 15, nil, true)
    local state = hud:label(head, "", 135, 12, 75, 13, right, true)
    local function mode(v)
        hud:status(state, v, v == "Panic" and "error" or v == "Farm on" and "success" or nil)
    end
    local activity = group:create_dropdown(
        "Preview_FarmState",
        { title = "Activity", options = { "Farm on", "Farm off", "Panic" }, callback = mode }
    )
    mode(activity:get_value())
    hud:label(detail, "Shadow Knight", 14, 10, 116, 14, nil, true)
    local health = hud:label(detail, "", 130, 10, 110, 13, right)
    local target = hud:meter(detail, 14, 36, 226)
    local function setHealth(v)
        health.Text = string.format("%.1fK / 50K", v / 2)
        target(v / 100)
    end
    local hp = group:create_slider(
        "Preview_TargetHP",
        { title = "Target HP", default = 64, increment = 1, suffix = "%", callback = setHealth }
    )
    setHealth(hp:get_value())
    for i, stat in ipairs({ { "DPS", "8.42K" }, { "Hits", "128" }, { "HP", "920 / 1K" } }) do
        local x = 14 + (i - 1) * 76
        hud:label(detail, stat[1], x, 48, 74, 12)
        hud:label(detail, stat[2], x, 66, 74, 15, nil, true)
    end
    hud:label(detail, "Level 72  ·  World 3", 14, 96, 142, 13, nil, true)
    hud:label(detail, "4 points", 156, 96, 84, 13, right)
    hud:meter(detail, 14, 121, 226)(0.72)
    hud:label(detail, "Next level", 14, 128, 76, 12)
    hud:label(detail, "84K XP  ·  7 min", 90, 128, 150, 13, right, true)
    hud:label(detail, "XP per minute", 14, 148, 120, 12)
    hud:label(detail, "12K", 134, 148, 106, 13, right, true)
    group:create_label({
        title = "Sample stats",
        text = "Drag the title to move the card. Use − to collapse it. Minimize the menu to see all HUDs.",
    })
end

do
    local hud = ui:create_hud({ name = "DanceHUD", dock = "right", width = 254, height = 44, detail_height = 148 })
    local group = hudControls("Dance Now!", "left", "songs", hud)
    local head, detail = hud.head, hud.detail
    ui:inline_icon(head, "songs", 18).Position = UDim2.fromOffset(11, 22)
    hud:label(head, "Dance Now!", 35, 12, 96, 15, nil, true)
    local state = hud:label(head, "", 131, 12, 79, 13, right, true)
    local song = hud:label(detail, "", 14, 9, 132, 14, nil, true)
    local bar = hud:label(detail, "", 146, 9, 94, 12, right)
    local progress = hud:meter(detail, 14, 35, 226)
    hud:label(detail, "Score", 14, 46, 120, 12)
    local score = hud:label(detail, "", 14, 65, 120, 19, nil, true)
    local grade = hud:label(detail, "", 134, 46, 106, 14, right, true)
    local timing = hud:label(detail, "", 134, 65, 106, 13, right)
    local map = hud:label(detail, "", 14, 95, 109, 13)
    local lock = hud:label(detail, "", 123, 95, 117, 13, right)
    local arrows = hud:label(detail, "", 14, 117, 109, 13)
    local space = hud:label(detail, "", 123, 117, 117, 13, right)
    local function setBar(v)
        local playing = v > 0 and v < 192
        hud:status(state, v == 0 and "Lobby" or playing and "Playing" or "Finished", playing and "success" or nil)
        bar.Text, score.Text = "Bar " .. v .. " / 192", danceScore(v)
        progress(v / 192)
    end
    local function setMode(v)
        local rush, freestyle = v == "Beat Rush", v == "Freestyle"
        song.Text = rush and "Rolling Star · RUSH" or freestyle and "Freestyle · 8246" or "Rolling Star · Classic"
        map.Text = freestyle and "Map  ·  Lift" or rush and "Map  ·  Pass" or "Map  ·  On"
        lock.Text = (rush or freestyle) and "Lock  ·  Off" or "Lock  ·  Perfect"
        arrows.Text = freestyle and "Arrows  ·  Off" or "Arrows  ·  On"
        space.Text = rush and "Space  ·  Rand: Great" or freestyle and "Space  ·  Off" or "Space  ·  Perfect"
    end
    local offsets = { INSANE = 2, PERFECT = -8, GREAT = 37, COOL = -92, BAD = 184, MISS = 321 }
    local function setGrade(v)
        local ms = offsets[v]
        hud:status(
            grade,
            v:sub(1, 1) .. v:sub(2):lower(),
            math.abs(ms) <= 20 and "success" or math.abs(ms) <= 160 and "warning" or "error"
        )
        timing.Text = string.format("%+d ms", ms)
    end
    local mode = group:create_dropdown(
        "Preview_DanceMode",
        { title = "Mode", options = { "Classic", "Beat Rush", "Freestyle" }, callback = setMode }
    )
    local rating = group:create_dropdown("Preview_DanceGrade", {
        title = "Last grade",
        options = { "INSANE", "PERFECT", "GREAT", "COOL", "BAD", "MISS" },
        default = "PERFECT",
        callback = setGrade,
    })
    local index = group:create_slider(
        "Preview_DanceBar",
        { title = "Song bar", minimum = 0, maximum = 192, default = 64, increment = 1, callback = setBar }
    )
    setMode(mode:get_value())
    setGrade(rating:get_value())
    setBar(index:get_value())
end

-- Local sample data only. Slot changes and playback stay inside this preview.
local emotes = ui:create_tab("Emotes", "emotes", "Cosmetics")
emotes:set_single_column(true)
local loadout = emotes:create_group({ title = "Loadout", icon = "layers", fold_below = 420 })
local collection = emotes:create_group("Collection", "left", "collection")
local names = {
    "Air Guitar",
    "Backflip",
    "Breakdance",
    "Cha Cha",
    "Clap",
    "Confetti",
    "Dance Party",
    "Drum Roll",
    "Facepalm",
    "Finger Guns",
    "Head Spin",
    "High Five",
    "Kick Step",
    "Laugh",
    "Moonwalk",
    "Point",
    "Robot",
    "Salute",
    "Shuffle",
    "Spin",
    "Stargazing",
    "Victory Dance",
    "Wave",
    "Windmill",
}
local owned = {
    [1] = true,
    [2] = true,
    [5] = true,
    [7] = true,
    [8] = true,
    [9] = true,
    [11] = true,
    [14] = true,
    [15] = true,
    [18] = true,
    [20] = true,
    [23] = true,
}
local slots = { 23, 2, 15, 5, 0, 0 }
local assigning, playing, filter, page = nil, nil, "All", 1
local slotButtons, filters, cells = {}, {}, {}
local h = touch and 44 or 34
local function widget(parent, class, name, text, accent)
    local obj = Instance.new(class)
    obj.Name, obj.Text, obj.Size = name, text, UDim2.fromOffset(0, h)
    obj.BackgroundTransparency = 1
    obj.TextTruncate = Enum.TextTruncate.AtEnd
    ui:style_inline(obj, accent)
    obj.Parent = parent
    return obj
end
local function button(parent, name, title, action)
    local b = widget(parent, "TextButton", name, title)
    b.Activated:Connect(action)
    return b
end
local function headerNote(group)
    local note = widget(group._head, "TextLabel", "Hint", "", true)
    note.Position, note.Size = UDim2.fromOffset(120, 0), UDim2.new(1, -154, 1, 0)
    note.TextXAlignment, note.TextSize = Enum.TextXAlignment.Right, 12
    return note
end
local slotHint, count = headerNote(loadout), headerNote(collection)
local rack = loadout._row(h)
local toolbar = collection._row(h + 10)
local search = widget(toolbar, "TextBox", "EmoteSearch", "")
search.PlaceholderText, search.ClearTextOnFocus = "Search emotes", false
search.TextXAlignment = Enum.TextXAlignment.Left
collection:index_inline(search, "Search emotes")
local grid = collection._row(0)
local footer = collection._row(h)
local status = widget(footer, "TextLabel", "Playback", "", true)
status.TextXAlignment = Enum.TextXAlignment.Left
local pager = widget(footer, "TextLabel", "Page", "")
local render
local function choose(id)
    if assigning then
        local old = table.find(slots, id)
        if old then
            slots[old] = 0
        end
        slots[assigning], assigning = id, nil
    else
        playing = id
    end
    render()
end
for i = 1, 6 do
    slotButtons[i] = button(rack, "Slot" .. i, "", function()
        if assigning == i then
            assigning = nil
        else
            assigning = i
        end
        render()
    end)
end
for i, title in ipairs({ "All", "Owned", "Equipped" }) do
    filters[i] = button(toolbar, title, title, function()
        filter, page = title, 1
        render()
    end)
end
for i = 1, 8 do
    local cell = {}
    local b = button(grid, "Emote" .. i, "", function()
        if cell.id then
            choose(cell.id)
        end
    end)
    cell.button = b
    cell.icon = ui:inline_icon(b, "play", 12)
    cell.title = widget(b, "TextLabel", "EmoteName", "")
    cell.title.TextXAlignment, cell.title.TextSize = Enum.TextXAlignment.Left, 14
    cell.badge = widget(b, "TextLabel", "Badge", "", true)
    cell.badge.Position, cell.badge.Size = UDim2.new(1, -70, 0, 0), UDim2.new(0, 64, 1, 0)
    cell.badge.TextXAlignment, cell.badge.TextSize = Enum.TextXAlignment.Right, 12
    cells[i] = cell
end
local empty = widget(grid, "TextLabel", "Empty", "No matching emotes")
empty.Size = UDim2.new(1, 0, 0, h)
local stop = button(footer, "Stop", "Stop", function()
    playing = nil
    render()
end)
local prev = button(footer, "Previous", "Prev", function()
    page -= 1
    render()
end)
local nextPage = button(footer, "Next", "Next", function()
    page += 1
    render()
end)
local function place(obj, x, y, w, height)
    obj.Position, obj.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, height or h)
end
local function tile(obj, index, columns, width, height)
    local step = (width + 6) / columns
    place(obj, (index - 1) % columns * step, math.floor((index - 1) / columns) * (height + 6), step - 6, height)
end
local width = 0
render = function()
    local narrow = width < 440
    local columns = narrow and 1 or 2
    local perPage = columns * 4
    local slotCols = width >= 624 and 6 or 3
    local cellH = math.max(h, 42)
    slotHint.Text = assigning and "Reselect to cancel" or "Select slot to assign"
    rack.Size = UDim2.new(1, 0, 0, (h + 6) * (6 / slotCols) - 6)
    for i, b in ipairs(slotButtons) do
        tile(b, i, slotCols, width, h)
        b.Text = i .. " · " .. (names[slots[i]] or "Empty")
        ui:select_inline(b, assigning == i)
    end
    toolbar.Size = UDim2.new(1, 0, 0, narrow and h * 2 + 16 or h + 10)
    place(search, 0, 0, narrow and width or width - 246)
    for i, b in ipairs(filters) do
        if narrow then
            tile(b, i + 3, 3, width, h)
        else
            place(b, width - 240 + (i - 1) * 82, 0, 76)
        end
        ui:select_inline(b, b.Text == filter)
    end
    local results = filterEmotes(names, owned, slots, filter, search.Text)
    local pages = math.max(1, math.ceil(#results / perPage))
    page = math.clamp(page, 1, pages)
    count.Text = assigning and ("Assign to slot " .. assigning)
        or (#results .. (#results == 1 and " emote" or " emotes"))
    empty.Visible = #results == 0
    local rows = math.clamp(math.ceil(#results / columns), 1, 4)
    grid.Size = UDim2.new(1, 0, 0, rows * (cellH + 6) + 4)
    for i, cell in ipairs(cells) do
        local id = i <= perPage and results[(page - 1) * perPage + i] or nil
        cell.id, cell.button.Visible = id, id ~= nil
        if not id then
            continue
        end
        tile(cell.button, i, columns, width, cellH)
        local slot = table.find(slots, id)
        local active = playing == id
        cell.title.Text = names[id]
        cell.badge.Text = active and "Playing" or slot and ("Slot " .. slot) or owned[id] and "Owned" or "Preview"
        cell.icon.Visible = not assigning
        local inset = assigning and 6 or 26
        cell.title.Position, cell.title.Size = UDim2.fromOffset(inset, 0), UDim2.new(1, -70 - inset, 1, 0)
        cell.title.TextColor3 = cell.button.TextColor3
        cell.badge.TextTransparency = (active or slot) and 0 or 0.25
    end
    local y = narrow and pages > 1 and h + 6 or 0
    footer.Size = UDim2.new(1, 0, 0, h + y)
    local edge = (narrow or pages == 1) and width or width - 192
    status.Text = playing and ("Playing · " .. names[playing]) or "Playback preview"
    place(status, 0, 0, edge - 66)
    stop.Visible = playing ~= nil
    place(stop, edge - 58, 0, 58)
    local x = narrow and (width - 172) / 2 or width - 172
    place(prev, x, y, 58)
    place(pager, x + 58, y, 56)
    place(nextPage, x + 114, y, 58)
    pager.Text = page .. " / " .. pages
    prev.Visible, pager.Visible, nextPage.Visible = pages > 1, pages > 1, pages > 1
    prev.Interactable, nextPage.Interactable = page > 1, page < pages
    prev.TextTransparency, nextPage.TextTransparency = page > 1 and 0 or 0.55, page < pages and 0 or 0.55
end
local function resize()
    local w = collection:inner_width()
    if width == w or w < 240 then
        return
    end
    if width >= 440 and w < 440 then
        page = 2 * page - 1
    elseif width < 440 and w >= 440 then
        page = math.ceil(page / 2)
    end
    width = w
    render()
end
collection.card:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
loadout.box:GetPropertyChangedSignal("Visible"):Connect(function()
    if loadout.folded and assigning then
        assigning = nil
        render()
    end
end)
search:GetPropertyChangedSignal("Text"):Connect(function()
    page = 1
    render()
end)
resize()

ui:create_settings({
    version = "Test build",
    description = "Preview preferences are saved separately from the main hub.",
})
hudTab:select()
return ui
