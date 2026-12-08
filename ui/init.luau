--[[
    NSMW shared UI
    One window shape, one About layout, one mobile fallback for every game.

    The loader puts this table in getgenv().NSMW_UI before running a game file,
    so a normal load costs no extra request. A hub run directly still fetches
    this file itself (see the UI block near its IMGUI section).
]]

local UI = {}
UI.VERSION = "1"

local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local LP = Players.LocalPlayer

local function viewport()
    local cam = workspace.CurrentCamera
    return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

function UI.isMobile()
    local vp = viewport()
    if vp.X < 720 or vp.Y < 520 then return true end
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function clampSize(w, h)
    local vp = viewport()
    w = math.clamp(w, 240, math.max(240, vp.X - 16))
    h = math.clamp(h, 220, math.max(220, vp.Y - 16))
    return w, h
end

function UI.window(ImGui, spec)
    spec = spec or {}
    local mobile = UI.isMobile()
    local vp = viewport()
    local w, h = clampSize(spec.width or 680, spec.height or 560)

    local Window = ImGui:CreateWindow({
        Title = mobile and "NSMW" or ("NSMW | " .. (spec.game or "Hub")),
        MinSize = Vector2.new(math.min(480, w), math.min(380, h)),
        NoClose = mobile,
    })

    -- SetOpen in this library reads self.Size, which is always the live frame
    -- size. Collapsing to the title bar then "restores" the 21 px bar. Keep the
    -- expanded size in a closure instead.
    local frame = Window.Window
    local titleBar = frame.Content.TitleBar
    local body = frame.Content.Body
    local resize = frame.ResizeGrab
    local toggleButton = titleBar.Left.Toggle.ToggleButton
    local expandedSize = UDim2.fromOffset(w, h)

    Window.SetOpen = function(self, open, noAnimation)
        open = open and true or false
        if not open then expandedSize = frame.Size end
        ImGui:HeaderAnimate(titleBar, true, open, titleBar, toggleButton)
        ImGui:Tween(resize, {
            TextTransparency = open and 0.6 or 1,
            Interactable = open,
        }, nil, noAnimation)
        ImGui:Tween(frame, {
            Size = open and expandedSize
                or UDim2.fromOffset(frame.AbsoluteSize.X, titleBar.AbsoluteSize.Y),
        }, nil, noAnimation)
        ImGui:Tween(body, { Visible = open }, nil, noAnimation)
        self.Open = open
        return self
    end

    local originalSetSize = Window.SetSize
    Window.SetSize = function(self, newSize)
        local result = originalSetSize(self, newSize)
        expandedSize = frame.Size
        return result
    end

    Window:SetSize(UDim2.fromOffset(w, h))
    Window:SetPosition(UDim2.fromOffset(
        math.max(8, math.floor((vp.X - w) / 2)),
        math.max(8, math.min(spec.top or 56, math.floor((vp.Y - h) / 2)))
    ))

    return Window, { mobile = mobile, width = w, height = h, imgui = ImGui }
end

function UI.fit(Window)
    local ok, body = pcall(function() return Window.Window.Content.Body end)
    if not ok or not body then return end
    local tallest = 0
    for _, child in ipairs(body:GetChildren()) do
        if child:IsA("GuiObject") and child.Visible and child.Name ~= "Template" then
            -- CollapsingHeader frames under-report their open body height, so
            -- measure the deepest visible descendant instead of the frame.
            local h = child.AbsoluteSize.Y
            local top = child.AbsolutePosition.Y
            for _, d in ipairs(child:GetDescendants()) do
                if d:IsA("GuiObject") and d.Visible then
                    local bottom = d.AbsolutePosition.Y + d.AbsoluteSize.Y - top
                    if bottom > h then h = bottom end
                end
            end
            if h > tallest then tallest = h end
        end
    end
    if tallest > 0 then
        pcall(function()
            body.CanvasSize = UDim2.fromOffset(0, math.ceil(tallest + 12))
        end)
    end
end

-- tabs = { { name = "Farm", tab = T.Farm }, ... } in display order.
-- On a phone the tab bar is replaced by one Sections dropdown, because seven
-- short buttons do not fit 360 px and the library bar does not scroll.
function UI.tabs(Window, tabs, env)
    env = env or {}
    local body = Window.Window.Content.Body
    local toolbar = Window.Window.Content.ToolBar
    local mobile = env.mobile == true
    local imgui = env.imgui

    local function fit()
        task.delay(0, function() UI.fit(Window) end)
    end

    local function show(item)
        pcall(function() Window:ShowTab(item.tab) end)
        fit()
    end

    -- A window with no tab template (or a hub that removed it) keeps the normal
    -- bar rather than erroring on a missing clone.
    if mobile and not toolbar:FindFirstChild("TabButton") then mobile = false end

    if mobile then
        for _, item in ipairs(tabs) do
            pcall(function() item.tab.Button.Visible = false end)
        end

        -- The bar's grid was sized for a dozen short buttons. Replace it with a
        -- single full-width row so the Sections trigger uses the whole strip.
        for _, child in ipairs(toolbar:GetChildren()) do
            if child:IsA("UIGridLayout") or child:IsA("UIListLayout") then
                child:Destroy()
            end
        end
        local row = Instance.new("UIListLayout")
        row.FillDirection = Enum.FillDirection.Horizontal
        row.SortOrder = Enum.SortOrder.LayoutOrder
        row.Parent = toolbar

        local btn = toolbar.TabButton:Clone()
        btn.Name = "NSMW_SectionMenu"
        btn.Visible = true
        btn.Text = "Sections: " .. (tabs[1] and tabs[1].name or "")
        btn.Size = UDim2.new(1, 0, 1, 0)
        btn.Position = UDim2.fromOffset(0, 0)
        btn.LayoutOrder = 0
        btn.TextXAlignment = Enum.TextXAlignment.Left
        btn.TextTruncate = Enum.TextTruncate.AtEnd
        btn.Parent = toolbar

        local menu = nil
        btn.Activated:Connect(function()
            if menu then
                pcall(function() menu:Close() end)
                menu = nil
                return
            end
            local items = {}
            for _, item in ipairs(tabs) do items[#items + 1] = item.name end
            menu = imgui:Dropdown({
                Parent = btn,
                Items = items,
                MaxSizeY = math.min(260, math.floor(viewport().Y * 0.5)),
                -- Dropdown calls Config:SetValue(value), so the first argument
                -- is the config itself, not the picked name.
                SetValue = function(_, value)
                    menu = nil
                    for _, item in ipairs(tabs) do
                        if item.name == value then
                            btn.Text = "Sections: " .. value
                            show(item)
                            break
                        end
                    end
                end,
                Closed = function() menu = nil end,
            })
        end)
    else
        for _, item in ipairs(tabs) do
            pcall(function()
                item.tab.Button.Activated:Connect(fit)
            end)
        end
    end

    if tabs[1] then show(tabs[1]) end

    -- A tab grows or shrinks while the hub is running (labels, claim rows).
    -- Re-fit whenever the visible page changes and once a second as a floor.
    pcall(function()
        for _, child in ipairs(body:GetChildren()) do
            if child:IsA("GuiObject") and child.Name ~= "Template" then
                child:GetPropertyChangedSignal("Visible"):Connect(fit)
            end
        end
        body.ChildAdded:Connect(function(child)
            if child:IsA("GuiObject") and child.Name ~= "Template" then
                child:GetPropertyChangedSignal("Visible"):Connect(fit)
            end
            fit()
        end)
    end)

    task.spawn(function()
        while Window.Window and Window.Window.Parent do
            task.wait(1)
            pcall(function() UI.fit(Window) end)
        end
    end)

    return fit
end

local function bullets(lines)
    local out = {}
    for _, line in ipairs(lines or {}) do out[#out + 1] = "- " .. tostring(line) end
    return table.concat(out, "\n")
end

local function para(parent, text)
    return parent:Label({
        Text = tostring(text or ""),
        TextWrapped = true,
        AutomaticSize = Enum.AutomaticSize.Y,
        Size = UDim2.new(1, 0, 0, 0),
    })
end

local function copyInvite()
    local ok = pcall(function()
        if setclipboard then setclipboard("discord.gg/nsmw") end
    end)
    print(ok and "[nsmw] copied discord.gg/nsmw" or "[nsmw] invite: discord.gg/nsmw")
end

-- Same About shape for every game: header, what it does, limits, community,
-- controls, build. Game-specific facts come in through spec, layout never does.
function UI.about(tab, spec)
    spec = spec or {}
    tab:Separator({ Text = "NSMW | " .. tostring(spec.game or "Hub") })
    para(tab, "by natsyn\n" .. tostring(spec.tagline or "") .. "\n" .. tostring(spec.build or ""))

    local what = tab:CollapsingHeader({ Title = "What it does", Open = true })
    para(what, bullets(spec.what))

    local notes = tab:CollapsingHeader({ Title = "Good to know", Open = true })
    para(notes, bullets(spec.notes))

    local community = tab:CollapsingHeader({ Title = "Community", Open = true })
    para(community, "Discord: discord.gg/nsmw")
    community:Button({ Text = "Copy Discord invite", Callback = copyInvite })

    local controls = tab:CollapsingHeader({ Title = "Controls", Open = true })
    para(controls, spec.controls or "Ctrl+U  show / hide window")
end

return UI
