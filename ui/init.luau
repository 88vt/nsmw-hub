-- NSMW UI — Starlight V2 (Nebula Softworks) drop-in adapter.
-- Consistent desktop + mobile interface across every games/*.luau script,
-- with persistent custom hide/show keybind, Starlight themes, and Lucide icons.

local HttpService      = game:GetService("HttpService")
local Lighting         = game:GetService("Lighting")
local Players          = game:GetService("Players")
local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local LP = Players.LocalPlayer

local UI = {}
UI.VERSION = "starlight-1.1"

local STARLIGHT_URL = "https://raw.githubusercontent.com/Nebula-Softworks/Starlight-Interface-Suite/master/Source.lua"
local PREFS_FILE    = "nsmw_ui_prefs.json"
local DEFAULT_LOGO  = "rbxasset://textures/loading/robloxTilt.png"
UI.LOGO_ID          = nil -- Optional numeric Roblox Image Asset ID override (nil = official Roblox logo)

-- Verified Lucide icon asset IDs from Nebula-Icon-Library (zero extra HTTP fetch)
local ICON_RULES = {
    { pat = "ghost",    id = 121912141443713 },
    { pat = "intel",    id = 77840020129555 },
    { pat = "snipe",    id = 114929017287945 },
    { pat = "target",   id = 81035867308138 },
    { pat = "parry",    id = 84528813312016 },
    { pat = "combat",   id = 89815227241465 },
    { pat = "farm",     id = 75482513098960 },
    { pat = "wiki",     id = 73094472868219 },
    { pat = "search",   id = 73094472868219 },
    { pat = "esp",      id = 97734789454128 },
    { pat = "visual",   id = 139722329189430 },
    { pat = "light",    id = 139722329189430 },
    { pat = "hud",      id = 109242208940047 },
    { pat = "move",     id = 99546940565021 },
    { pat = "speed",    id = 99546940565021 },
    { pat = "tp",       id = 90646250576973 },
    { pat = "tele",     id = 90646250576973 },
    { pat = "upg",      id = 116886197130999 },
    { pat = "progress", id = 116886197130999 },
    { pat = "shop",     id = 128835919419658 },
    { pat = "pet",      id = 92297066485556 },
    { pat = "sell",     id = 128835919419658 },
    { pat = "avatar",   id = 81899856845503 },
    { pat = "cosmet",   id = 130602425201313 },
    { pat = "effect",   id = 109636225248973 },
    { pat = "world",    id = 111578783307093 },
    { pat = "event",    id = 78769660969441 },
    { pat = "keybind",  id = 78021479821645 },
    { pat = "interface",id = 78021479821645 },
    { pat = "theme",    id = 72590019059979 },
    { pat = "comm",     id = 103253555420242 },
    { pat = "discord",  id = 103253555420242 },
    { pat = "config",   id = 101463883805422 },
    { pat = "util",     id = 104021219611587 },
    { pat = "action",   id = 108764185264619 },
    { pat = "about",    id = 117194610053749 },
    { pat = "evid",     id = 77840020129555 },
    { pat = "log",      id = 117355392623233 },
}

local function resolveIcon(label, fallback)
    local n = tostring(label or ""):lower()
    for _, r in ipairs(ICON_RULES) do
        if n:find(r.pat, 1, true) then return r.id end
    end
    return fallback or 92401939426051
end

local STARLIGHT_THEMES = {
    "Starlight", "Tokyo Night", "Catppuccin Mocha", "Hollywood Dark",
    "Nebula", "Crimson", "Orca", "Evergreen", "Luna", "Glacier",
    "Pacific", "Neo (Dark)", "OperaGX", "Catppuccin Macchiato",
}

local function loadPrefs()
    local prefs = { keybind = "RightShift", logo = nil, theme = "Starlight" }
    if type(isfile) == "function" and type(readfile) == "function" then
        local okE, exists = pcall(isfile, PREFS_FILE)
        if okE and exists then
            local okR, raw = pcall(readfile, PREFS_FILE)
            if okR and type(raw) == "string" then
                local okD, data = pcall(function() return HttpService:JSONDecode(raw) end)
                if okD and type(data) == "table" then
                    if type(data.keybind) == "string" and Enum.KeyCode[data.keybind] then
                        prefs.keybind = data.keybind
                    end
                    if tonumber(data.logo) then
                        prefs.logo = tonumber(data.logo)
                    end
                    if type(data.theme) == "string" and data.theme ~= "" then
                        prefs.theme = data.theme
                    end
                end
            end
        end
    end
    return prefs
end

local function savePrefs(prefs)
    if type(writefile) ~= "function" then return end
    pcall(function()
        writefile(PREFS_FILE, HttpService:JSONEncode(prefs))
    end)
end

local PREFS = loadPrefs()

local function viewport()
    local cam = workspace.CurrentCamera
    return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

function UI.isMobile()
    if UI.forceMobile ~= nil then return UI.forceMobile == true end
    local vp = viewport()
    if vp.X < 740 or vp.Y < 500 then return true end
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function fetchStarlight()
    local G = type(getgenv) == "function" and getgenv() or nil
    local fn = G and G._NSMW_STARLIGHT_FN
    if type(fn) ~= "function" then
        local ok, src = pcall(function() return game:HttpGet(STARLIGHT_URL) end)
        if not ok or type(src) ~= "string" or #src < 1000 then
            return nil, "failed to download Starlight"
        end
        local compiled, cerr = loadstring(src, "=starlight")
        if not compiled then return nil, "compile failed: " .. tostring(cerr) end
        fn = compiled
        if G then G._NSMW_STARLIGHT_FN = fn end
    end
    local okR, lib = pcall(fn)
    if not okR or type(lib) ~= "table" then return nil, "init failed: " .. tostring(lib) end
    return lib, nil
end

local function stripHeavyBlur()
    local cam = workspace.CurrentCamera
    if cam then
        local bf = cam:FindFirstChild("Starlight Blur Elements")
        if bf then pcall(function() bf:Destroy() end) end
    end
    for _, ch in ipairs(Lighting:GetChildren()) do
        if ch.Name:find("starlightBlur_", 1, true) then
            pcall(function() ch:Destroy() end)
        end
    end
end

local function applyWindowLogo(sg, customId)
    local img = customId and ("rbxassetid://" .. tostring(customId)) or DEFAULT_LOGO
    if sg then
        local mw = sg:FindFirstChild("MainWindow")
        local sb = mw and mw:FindFirstChild("Sidebar")
        local ic = sb and sb:FindFirstChild("Icon")
        if ic and ic:IsA("ImageLabel") then ic.Image = img end
    end
    local pg = LP and LP:FindFirstChildOfClass("PlayerGui")
    local tg = pg and pg:FindFirstChild("NSMW_MenuToggle")
    local ic2 = tg and tg:FindFirstChild("Logo", true)
    if ic2 and ic2:IsA("ImageLabel") then ic2.Image = img end
end

local function createFloatingToggle(mobile, logoId, onToggle)
    local pg = LP and LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return nil end
    local old = pg:FindFirstChild("NSMW_MenuToggle")
    if old then pcall(function() old:Destroy() end) end

    local sg = Instance.new("ScreenGui")
    sg.Name = "NSMW_MenuToggle"
    sg.ResetOnSpawn = false
    sg.IgnoreGuiInset = true
    sg.DisplayOrder = 130
    sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    pcall(function()
        sg:SetAttribute("UiWith", "Scope ShotCutscene GunGame SleighRun SleighEnding SleighIntro")
    end)
    sg.Parent = pg

    local sz = mobile and 44 or 38
    local btn = Instance.new("TextButton")
    btn.Name = "ToggleBtn"
    btn.Size = UDim2.fromOffset(sz, sz)
    btn.Position = UDim2.fromOffset(14, 64)
    btn.BackgroundColor3 = Color3.fromRGB(18, 22, 32)
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Text = ""
    btn.Visible = mobile
    btn.ZIndex = 2
    btn.Parent = sg
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 11); c.Parent = btn
    local st = Instance.new("UIStroke"); st.Color = Color3.fromRGB(40, 49, 68); st.Thickness = 1; st.Parent = btn

    local sh = Instance.new("ImageLabel")
    sh.BackgroundTransparency = 1
    sh.AnchorPoint = Vector2.new(0.5, 0.5)
    sh.Position = UDim2.fromScale(0.5, 0.5)
    sh.Size = UDim2.new(1, 24, 1, 24)
    sh.ZIndex = 1
    sh.Image = "rbxassetid://6015897843"
    sh.ImageColor3 = Color3.new(0, 0, 0)
    sh.ImageTransparency = 0.42
    sh.ScaleType = Enum.ScaleType.Slice
    sh.SliceCenter = Rect.new(49, 49, 450, 450)
    sh.Parent = btn

    local logo = Instance.new("ImageLabel")
    logo.Name = "Logo"
    logo.Size = UDim2.fromOffset(mobile and 24 or 22, mobile and 24 or 22)
    logo.AnchorPoint = Vector2.new(0.5, 0.5)
    logo.Position = UDim2.fromScale(0.5, 0.5)
    logo.BackgroundTransparency = 1
    logo.Image = logoId and ("rbxassetid://" .. tostring(logoId)) or DEFAULT_LOGO
    logo.ImageColor3 = Color3.fromRGB(241, 245, 252)
    logo.ZIndex = 3
    logo.Parent = btn

    local dot = Instance.new("Frame")
    dot.Size = UDim2.fromOffset(7, 7)
    dot.Position = UDim2.new(1, -10, 1, -10)
    dot.BackgroundColor3 = Color3.fromRGB(75, 225, 145)
    dot.BorderSizePixel = 0
    dot.ZIndex = 4
    dot.Parent = btn
    local dc = Instance.new("UICorner"); dc.CornerRadius = UDim.new(1, 0); dc.Parent = dot

    local conns = {}
    local dragging, moved, dragStart, startPos = false, false, nil, nil
    local function isP(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
    local function isM(i) return i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch end
    btn.InputBegan:Connect(function(inp)
        if isP(inp) then dragging = true; moved = false; dragStart = inp.Position; startPos = btn.Position end
    end)
    conns[#conns + 1] = UserInputService.InputChanged:Connect(function(inp)
        if dragging and isM(inp) and dragStart and startPos then
            local d = inp.Position - dragStart
            if d.Magnitude > 5 then moved = true end
            if moved then
                btn.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
            end
        end
    end)
    conns[#conns + 1] = UserInputService.InputEnded:Connect(function(inp)
        if dragging and isP(inp) then
            dragging = false
            if not moved and onToggle then pcall(onToggle) end
        end
    end)

    return {
        sync = function(isOpen)
            btn.Visible = mobile or (not isOpen)
            dot.BackgroundColor3 = isOpen and Color3.fromRGB(75, 225, 145) or Color3.fromRGB(100, 116, 139)
        end,
        destroy = function()
            for _, cn in ipairs(conns) do pcall(function() cn:Disconnect() end) end
            conns = {}
            pcall(function() sg:Destroy() end)
        end,
    }
end

local function cleanupLegacyImGui()
    local roots = {}
    local pg = LP and LP:FindFirstChildOfClass("PlayerGui")
    if pg then roots[#roots + 1] = pg end
    pcall(function()
        if type(gethui) == "function" then roots[#roots + 1] = gethui() end
    end)
    pcall(function() roots[#roots + 1] = game:GetService("CoreGui") end)
    local legacyNames = { DepsoImGui = true, NSMW_EvadeUI = true, NSMW_AnimeUI = true }
    for _, root in ipairs(roots) do
        if root then
            for _, ch in ipairs(root:GetChildren()) do
                if ch:IsA("ScreenGui") and legacyNames[ch.Name] then
                    pcall(function() ch:Destroy() end)
                end
            end
        end
    end
    if G and type(G.ImGui) == "table" and not G.ImGui._nsmwShim then
        pcall(function()
            if typeof(G.ImGui.ScreenGui) == "Instance" then
                G.ImGui.ScreenGui:Destroy()
            end
        end)
        G.ImGui = nil
    end
end

local function makeImGuiShim()
    local shim = {
        _nsmwShim = true,
        Windows = {},
        ScreenGui = nil,
    }
    function shim:CreateWindow(cfg)
        cfg = cfg or {}
        local hud = UI.hud({
            name = "NSMW_HUD_" .. tostring(cfg.Title or "HUD"):gsub("%W+", ""),
            title = tostring(cfg.Title or "HUD"),
            visible = cfg.Visible ~= false,
        })
        local win = { Visible = cfg.Visible ~= false, _hud = hud }
        function win:SetVisible(v)
            self.Visible = v and true or false
            if hud then hud:SetVisible(self.Visible) end
            return self
        end
        function win:Label(lcfg)
            lcfg = lcfg or {}
            local txt = tostring(lcfg.Text or "")
            if hud then hud:SetFooter(txt) end
            return setmetatable({}, {
                __index = function(_, k) if k == "Text" then return txt end end,
                __newindex = function(_, k, v)
                    if k == "Text" then
                        txt = tostring(v or "")
                        if hud then hud:SetFooter(txt) end
                    end
                end,
            })
        end
        function win:Separator() return nil end
        function win:Remove()
            if hud then hud:Destroy() end
        end
        return win
    end
    return shim
end

local function findStarlightGui()
    local pg = LP and LP:FindFirstChildOfClass("PlayerGui")
    local roots = { pg }
    pcall(function()
        if type(gethui) == "function" then table.insert(roots, 1, gethui()) end
    end)
    pcall(function() table.insert(roots, game:GetService("CoreGui")) end)
    for _, root in ipairs(roots) do
        if root then
            for _, ch in ipairs(root:GetChildren()) do
                if ch:IsA("ScreenGui") and ch.Name:lower():find("starlight", 1, true) then
                    return ch
                end
            end
        end
    end
    return nil
end

-- ── Groupbox -> NSMW Widget Adapter ──────────────────────────────────────────

local function wrapGroupbox(getGb, ctx)
    local api = {}

    local function nextId(prefix)
        ctx.seq = ctx.seq + 1
        return prefix .. "_" .. tostring(ctx.seq)
    end

    function api:Separator(cfg)
        cfg = cfg or {}
        local gb = getGb()
        if not gb then return nil end
        pcall(function() gb:CreateDivider() end)
        if cfg.Text and cfg.Text ~= "" then
            return api:Label({ Text = tostring(cfg.Text) })
        end
        return nil
    end

    function api:Label(cfg)
        cfg = cfg or {}
        local gb = getGb()
        local txt = tostring(cfg.Text or "")
        local id = nextId("lbl")
        -- Use Paragraph for live-updating or multi-line labels so text wraps cleanly without clipping
        local usePara = (type(cfg.NewInstanceCallback) == "function")
            or (txt:find("\n") ~= nil)
            or (#txt > 48)
            or (cfg.TextWrapped == true)
        local el = nil

        if gb then
            if usePara then
                local ok, res = pcall(function()
                    return gb:CreateParagraph({ Name = tostring(cfg.Title or ""), Content = txt }, id)
                end)
                if ok then
                    el = res
                    if not cfg.Title or cfg.Title == "" then
                        task.spawn(function()
                            local deadline = os.clock() + 1.5
                            while el and not el.Instance and os.clock() < deadline do task.wait(0.03) end
                            if el and el.Instance then
                                local hdr = el.Instance:FindFirstChild("Header")
                                if hdr and hdr:IsA("GuiObject") and hdr.Text == "" then
                                    hdr.Visible = false
                                end
                            end
                        end)
                    end
                end
            else
                local ok, res = pcall(function()
                    return gb:CreateLabel({ Name = txt }, id)
                end)
                if ok then el = res end
            end
        end

        local curText = txt
        local function applyText(newTxt)
            curText = tostring(newTxt or "")
            if not el then return end
            pcall(function()
                if usePara then
                    if el.Instance and el.Instance:FindFirstChild("Content") then
                        el.Instance.Content.Text = curText
                    elseif type(el.Set) == "function" then
                        el:Set({ Name = tostring(cfg.Title or ""), Content = curText }, id)
                    end
                else
                    if el.Instance and el.Instance:FindFirstChild("Header") then
                        el.Instance.Header.Text = curText
                    elseif type(el.Set) == "function" then
                        el:Set({ Name = curText }, id)
                    end
                end
            end)
        end

        local proxy = setmetatable({ Instance = el }, {
            __index = function(_, k)
                if k == "Text" then return curText end
                return el and el[k] or nil
            end,
            __newindex = function(_, k, v)
                if k == "Text" then applyText(v) end
            end,
        })
        if type(cfg.NewInstanceCallback) == "function" then
            pcall(cfg.NewInstanceCallback, proxy)
        end
        return proxy
    end

    function api:Paragraph(cfg)
        cfg = cfg or {}
        local gb = getGb()
        local id = nextId("par")
        local curTitle = tostring(cfg.Title or cfg.Name or "")
        local curText = tostring(cfg.Text or cfg.Content or "")
        local el = nil
        if gb then
            local ok, res = pcall(function()
                return gb:CreateParagraph({ Name = curTitle, Content = curText }, id)
            end)
            if ok then
                el = res
                if curTitle == "" then
                    task.spawn(function()
                        local deadline = os.clock() + 1.5
                        while el and not el.Instance and os.clock() < deadline do task.wait(0.02) end
                        if el and el.Instance then
                            local h = el.Instance:FindFirstChild("Header")
                            if h and h:IsA("GuiObject") and h.Text == "" then h.Visible = false end
                        end
                    end)
                end
            end
        end
        local function apply()
            if not el then return end
            pcall(function()
                if el.Instance then
                    local c = el.Instance:FindFirstChild("Content")
                    if c then c.Text = curText end
                    local h = el.Instance:FindFirstChild("Header")
                    if h then h.Text = curTitle; h.Visible = curTitle ~= "" end
                elseif type(el.Set) == "function" then
                    el:Set({ Name = curTitle, Content = curText }, id)
                end
            end)
        end
        return setmetatable({ Instance = el }, {
            __index = function(_, k)
                if k == "Text" then return curText end
                if k == "Title" then return curTitle end
                return el and el[k] or nil
            end,
            __newindex = function(_, k, v)
                if k == "Text" then curText = tostring(v or ""); apply()
                elseif k == "Title" then curTitle = tostring(v or ""); apply() end
            end,
        })
    end

    function api:Button(cfg)
        cfg = cfg or {}
        local gb = getGb()
        local id = nextId("btn")
        local curText = tostring(cfg.Text or "Button")
        local el = nil
        if gb then
            local ok, res = pcall(function()
                local opts = {
                    Name = curText,
                    Style = cfg.Primary and 1 or (cfg.Style or 2),
                    Callback = function()
                        if type(cfg.Callback) == "function" then pcall(cfg.Callback) end
                    end,
                }
                if cfg.Icon then opts.Icon = cfg.Icon end
                if cfg.Tooltip then opts.Tooltip = tostring(cfg.Tooltip) end
                if cfg.Center ~= nil then opts.CenterContent = cfg.Center end
                return gb:CreateButton(opts, id)
            end)
            if ok then el = res end
        end
        local function setText(t)
            curText = tostring(t or "")
            if el then
                pcall(function()
                    if el.Instance then
                        local lbl = el.Instance:FindFirstChild("Title", true) or el.Instance:FindFirstChild("Header", true)
                        if lbl and lbl:IsA("TextLabel") then lbl.Text = curText; return end
                    end
                    if type(el.Set) == "function" then el:Set({ Name = curText }, id) end
                end)
            end
        end
        local handle = {
            Instance = el,
            SetText = function(_, t) setText(t) end,
        }
        return setmetatable(handle, {
            __index = function(_, k)
                if k == "Text" then return curText end
                return el and el[k] or nil
            end,
            __newindex = function(_, k, v)
                if k == "Text" then setText(v) end
            end,
        })
    end

    function api:Checkbox(cfg)
        cfg = cfg or {}
        local gb = getGb()
        local id = nextId("tog")
        local val = cfg.Value == true
        local suppress = false
        local handle = {}
        local el = nil
        if gb then
            local ok, res = pcall(function()
                return gb:CreateToggle({
                    Name = tostring(cfg.Label or "Toggle"),
                    CurrentValue = val,
                    Style = 2,
                    Callback = function(v)
                        val = v and true or false
                        if not suppress and type(cfg.Callback) == "function" then
                            pcall(cfg.Callback, handle, val)
                        end
                    end,
                }, id)
            end)
            if ok then el = res end
        end
        handle.Instance = el
        function handle:GetValue() return val end
        function handle:SetValue(v, fireCb)
            val = v and true or false
            if el and type(el.Set) == "function" then
                suppress = not (fireCb == true)
                pcall(function() el:Set({ CurrentValue = val }) end)
                suppress = false
            end
        end
        handle.SetTicked = handle.SetValue
        return handle
    end

    function api:Slider(cfg)
        cfg = cfg or {}
        local gb = getGb()
        local id = nextId("sld")
        local mn = tonumber(cfg.MinValue) or 0
        local mx = tonumber(cfg.MaxValue) or 100
        if mx <= mn then mx = mn + 1 end
        local val = math.clamp(tonumber(cfg.Value) or mn, mn, mx)
        local fmt = type(cfg.Format) == "string" and cfg.Format or "%.2f"
        local inc = fmt:find("%.0f") and 1 or (fmt:find("%.1f") and 0.1 or 0.05)
        local suffix = fmt:gsub("%%[%d%.]*[fdgs]", "")
        local suppress = false
        local handle = {}
        local el = nil
        if gb then
            local ok, res = pcall(function()
                return gb:CreateSlider({
                    Name = tostring(cfg.Label or "Slider"),
                    Range = { mn, mx },
                    Increment = inc,
                    CurrentValue = val,
                    Suffix = suffix ~= "" and suffix or nil,
                    Callback = function(v)
                        val = tonumber(v) or val
                        if not suppress and type(cfg.Callback) == "function" then
                            pcall(cfg.Callback, handle, val)
                        end
                    end,
                }, id)
            end)
            if ok then el = res end
        end
        handle.Instance = el
        function handle:GetValue() return val end
        function handle:SetValue(v, fireCb)
            val = math.clamp(tonumber(v) or mn, mn, mx)
            if el and type(el.Set) == "function" then
                suppress = not (fireCb == true)
                pcall(function() el:Set({ CurrentValue = val }) end)
                suppress = false
            end
        end
        return handle
    end

    function api:InputText(cfg)
        cfg = cfg or {}
        local gb = getGb()
        local id = nextId("inp")
        local val = tostring(cfg.Value or "")
        local handle = {}
        local el = nil
        if gb then
            local lbl = (cfg.Label and cfg.Label ~= "") and tostring(cfg.Label) or "Search"
            local ok, res = pcall(function()
                return gb:CreateInput({
                    Name = lbl,
                    CurrentValue = val,
                    PlaceholderText = tostring(cfg.PlaceHolder or cfg.Placeholder or ""),
                    RemoveTextAfterFocusLost = false,
                    Callback = function(text)
                        val = tostring(text or "")
                        if type(cfg.Callback) == "function" then
                            pcall(cfg.Callback, handle, val)
                        end
                    end,
                }, id)
            end)
            if ok then el = res end
        end
        handle.Instance = el
        function handle:GetValue() return val end
        function handle:SetValue(v, fireCb)
            val = tostring(v or "")
            if el and type(el.Set) == "function" then
                pcall(function() el:Set({ CurrentValue = val }) end)
            end
            if fireCb and type(cfg.Callback) == "function" then pcall(cfg.Callback, handle, val) end
        end
        return handle
    end

    function api:Combo(cfg)
        cfg = cfg or {}
        local gb = getGb()
        local id = nextId("cmb")
        local items = type(cfg.Items) == "table" and cfg.Items or {}
        local sel = cfg.Selected or cfg.Value or cfg.Placeholder or items[1] or ""
        local handle = {}
        local dd = nil

        if gb then
            local ok, lblEl = pcall(function()
                return gb:CreateLabel({ Name = tostring(cfg.Label or "Select") }, id)
            end)
            if ok and lblEl then
                task.spawn(function()
                    local deadline = os.clock() + 2
                    while not lblEl.Instance and os.clock() < deadline do task.wait(0.03) end
                    if not lblEl.Instance then return end
                    local okD, res = pcall(function()
                        return lblEl:AddDropdown({
                            Options = items,
                            CurrentOption = sel ~= "" and { tostring(sel) } or {},
                            MultipleOptions = false,
                            Callback = function(opts)
                                local picked = type(opts) == "table" and opts[1] or opts
                                if picked ~= nil then
                                    sel = picked
                                    if type(cfg.Callback) == "function" then
                                        pcall(cfg.Callback, handle, sel)
                                    end
                                end
                            end,
                        }, id .. "_dd")
                    end)
                    if okD then dd = res end
                end)
            end
        end

        function handle:GetValue() return sel end
        function handle:SetValue(v, fireCb)
            sel = v
            if dd and type(dd.Set) == "function" then
                pcall(function() dd:Set({ CurrentOption = { tostring(v) } }) end)
            end
            if fireCb and type(cfg.Callback) == "function" then pcall(cfg.Callback, handle, sel) end
        end
        function handle:SetItems(newItems)
            items = type(newItems) == "table" and newItems or {}
            if dd and type(dd.Set) == "function" then
                pcall(function() dd:Set({ Options = items }) end)
            end
        end
        return handle
    end

    function api:Keybind(cfg)
        cfg = cfg or {}
        local gb = getGb()
        local id = nextId("kb")
        local curKc = typeof(cfg.Value) == "EnumItem" and cfg.Value or Enum.KeyCode.Unknown
        local curName = curKc.Name
        local handle = {}
        local bindEl = nil

        if gb then
            local ok, lblEl = pcall(function()
                return gb:CreateLabel({ Name = tostring(cfg.Label or "Keybind") }, id)
            end)
            if ok and lblEl then
                task.spawn(function()
                    local deadline = os.clock() + 2
                    while not lblEl.Instance and os.clock() < deadline do task.wait(0.03) end
                    if not lblEl.Instance then return end
                    local okB, res = pcall(function()
                        return lblEl:AddBind({
                            CurrentValue = curName,
                            HoldToInteract = false,
                            SyncToggleState = false,
                            Callback = function() end,
                            BindChanged = function(newKey)
                                local raw = typeof(newKey) == "EnumItem" and newKey.Name or tostring(newKey or "")
                                local kName = raw:gsub("^Enum%.KeyCode%.", "")
                                local okK, kc = pcall(function() return Enum.KeyCode[kName] end)
                                if okK and kc then
                                    curKc = kc
                                    curName = kc.Name
                                    if type(cfg.Callback) == "function" then
                                        pcall(cfg.Callback, handle, kc)
                                    end
                                end
                            end,
                        }, id .. "_kb")
                    end)
                    if okB then bindEl = res end
                end)
            end
        end

        function handle:GetValue() return curKc end
        function handle:SetValue(v, fireCb)
            if typeof(v) == "EnumItem" then
                curKc = v
                curName = v.Name
            elseif type(v) == "string" then
                local okK, kc = pcall(function() return Enum.KeyCode[v] end)
                if okK and kc then curKc = kc; curName = kc.Name end
            end
            if bindEl and type(bindEl.Set) == "function" then
                pcall(function() bindEl:Set({ CurrentValue = curName }) end)
            end
            if fireCb and type(cfg.Callback) == "function" then
                pcall(cfg.Callback, handle, curKc)
            end
        end
        return handle
    end

    function api:Row()
        return api
    end

    return api
end

function UI.themeColors(star)
    local t = star and star.CurrentTheme
    local bg = type(t) == "table" and t.Backgrounds or nil
    local fg = type(t) == "table" and t.Foregrounds or nil
    return {
        dark        = (bg and bg.Dark) or Color3.fromRGB(23, 25, 29),
        surface     = (bg and bg.Medium) or Color3.fromRGB(27, 29, 33),
        card        = (bg and bg.Groupbox) or Color3.fromRGB(33, 36, 42),
        hover       = Color3.fromRGB(43, 47, 56),
        input       = (bg and bg.Highlight) or Color3.fromRGB(17, 19, 22),
        border      = (fg and fg.Dark) or Color3.fromRGB(65, 69, 77),
        borderHover = (fg and fg.DarkHover) or Color3.fromRGB(85, 89, 97),
        text        = (fg and fg.Light) or Color3.fromRGB(245, 247, 250),
        muted       = (fg and fg.Medium) or Color3.fromRGB(165, 165, 165),
        accent      = Color3.fromRGB(96, 165, 250),
        accentBg    = Color3.fromRGB(30, 52, 82),
    }
end

-- ── Window Factory ───────────────────────────────────────────────────────────

function UI.window(_ImGui, spec)
    spec = spec or {}
    local mobile = UI.isMobile()
    local vp = viewport()

    local G = type(getgenv) == "function" and getgenv() or nil
    cleanupLegacyImGui()

    if G and G._NSMW_STARLIGHT and type(G._NSMW_STARLIGHT.Destroy) == "function" then
        pcall(function() G._NSMW_STARLIGHT:Destroy() end)
        G._NSMW_STARLIGHT = nil
    end

    local Starlight, err = fetchStarlight()
    if not Starlight then
        error("[nsmw-ui] Starlight load error: " .. tostring(err))
    end
    if G then G._NSMW_STARLIGHT = Starlight end

    -- Disable Starlight's heavy 4,800-object fade loop; use F15 (never "Unknown", which matches mouse/touch!).
    Starlight.WindowKeybind = "F15"

    local w, h
    if mobile then
        w = math.clamp(math.floor(vp.X * 0.92), 340, 560)
        h = math.clamp(math.floor(vp.Y * 0.82), 300, 520)
    else
        w = math.clamp(math.floor(vp.X * 0.56), 880, math.min(1080, math.max(880, vp.X - 48)))
        h = math.clamp(math.floor(vp.Y * 0.68), 540, math.min(680, math.max(540, vp.Y - 48)))
    end

    local logoId = tonumber(G and G.NSMW_LOGO) or tonumber(PREFS.logo) or tonumber(spec.logo) or tonumber(UI.LOGO_ID)

    local SWin = Starlight:CreateWindow({
        Name = "discord.gg/nsmw",
        Subtitle = tostring(spec.game or "Hub"),
        Icon = logoId or 130602425201313,
        LoadingEnabled = false,
        BuildWarnings = false,
        InterfaceAdvertisingPrompts = false,
        NotifyOnCallbackError = false,
        DefaultSize = UDim2.fromOffset(w, h),
        FileSettings = {
            RootFolder = "NSMW",
            ConfigFolder = "Configs",
            ThemeFolder = "Themes",
        },
    })

    local tabSections = {}
    local defaultSectionName = tostring(spec.game or "Modules")
    local function getTabSection(secName)
        local key = (secName and secName ~= "") and tostring(secName) or defaultSectionName
        if not tabSections[key] then
            tabSections[key] = SWin:CreateTabSection(key, true)
        end
        return tabSections[key]
    end
    local sg = findStarlightGui()
    if sg then
        pcall(function()
            sg:SetAttribute("UiWith", "Scope ShotCutscene GunGame SleighRun SleighEnding SleighIntro")
            local mt = sg:FindFirstChild("MobileToggle")
            if mt and mt:IsA("GuiObject") then mt.Visible = false end
        end)
        pcall(applyWindowLogo, sg, logoId)
    end
    if G then
        if type(G.ImGui) ~= "table" or not G.ImGui._nsmwShim then
            G.ImGui = makeImGuiShim()
        end
        G.ImGui.ScreenGui = sg
    end

    -- Apply saved theme (lightweight, no 3,500-instance colorpicker bloat) and strip heavy 3D camera blur
    if PREFS.theme and PREFS.theme ~= "Starlight" then
        task.defer(function() pcall(function() Starlight:SetTheme(PREFS.theme) end) end)
    end
    task.defer(stripHeavyBlur)
    task.delay(0.8, stripHeavyBlur)

    local ctx = { seq = 0, mobile = mobile }
    local tabCount = 0
    local keyConn = nil
    local floatToggle = nil
    local zConns = {}

    local Window = {
        Open = true,
        Window = sg,
        ScreenGui = sg,
        Starlight = Starlight,
    }

    floatToggle = createFloatingToggle(mobile, logoId, function()
        Window:SetVisible(not Window.Open)
    end)

    -- Instant 0ms hide/show toggle on user's chosen PC keybind (zero 4,800-tween hitch!)
    keyConn = UserInputService.InputBegan:Connect(function(inp, proc)
        if proc or UserInputService:GetFocusedTextBox() then return end
        local kcName = PREFS.keybind
        if kcName and kcName ~= "" then
            local okK, kc = pcall(function() return Enum.KeyCode[kcName] end)
            if okK and kc and inp.KeyCode == kc then
                Window:SetVisible(not Window.Open)
            end
        end
    end)

    UI.notify = function(title, content, dur)
        pcall(function()
            Starlight:Notification({
                Title = tostring(title or "NSMW"),
                Content = tostring(content or ""),
                Duration = dur or 3.0,
            })
        end)
    end

    function Window:CreateTab(tcfg)
        tcfg = tcfg or {}
        tabCount = tabCount + 1
        local name = tostring(tcfg.Name or ("Tab " .. tostring(tabCount)))
        local cols = (not mobile and w >= 860) and 2 or 1

        local sec = getTabSection(tcfg.Section)
        local sTab = sec:CreateTab({
            Name = name,
            Columns = cols,
            Icon = tcfg.Icon or resolveIcon(name, 92401939426051),
        }, "nsmw_tab_" .. tostring(tabCount))

        local function attachZLift(body)
            if typeof(body) ~= "Instance" then return body end
            local function lift(obj)
                if obj:IsA("GuiObject") and obj.ZIndex < 6 then
                    obj.ZIndex = 6
                end
            end
            for _, d in ipairs(body:GetDescendants()) do lift(d) end
            zConns[#zConns + 1] = body.DescendantAdded:Connect(lift)
            return body
        end

        local function waitGbBody(gb)
            if not gb then return nil end
            local dl = os.clock() + 1.0
            while not gb.ParentingItem and os.clock() < dl do task.wait() end
            return attachZLift(gb.ParentingItem)
        end

        local gbCount = 0
        local defaultGb = nil
        local function ensureDefaultGb()
            if not defaultGb then
                gbCount = gbCount + 1
                defaultGb = sTab:CreateGroupbox({
                    Name = "Status",
                    Icon = 109242208940047,
                    Column = 1,
                    Style = 1,
                }, "nsmw_gb_" .. tostring(tabCount) .. "_0")
                waitGbBody(defaultGb)
            end
            return defaultGb
        end

        local tabObj = wrapGroupbox(ensureDefaultGb, ctx)
        tabObj.Name = name
        tabObj.StarlightTab = sTab
        tabObj.Starlight = Starlight
        tabObj.Columns = cols
        setmetatable(tabObj, {
            __index = function(_, k)
                if k == "ChildContainer" or k == "Content" then
                    return defaultGb and defaultGb.ParentingItem or nil
                end
                return nil
            end,
        })

        -- Skip redundant top "NSMW | ..." banners on tabs so groupboxes sit cleanly at the top
        local baseSep = tabObj.Separator
        function tabObj:Separator(scfg)
            if scfg and type(scfg.Text) == "string" and scfg.Text:find("NSMW") and not defaultGb then
                return nil
            end
            return baseSep(self, scfg)
        end

        function tabObj:CollapsingHeader(hcfg)
            hcfg = hcfg or {}
            gbCount = gbCount + 1
            local col = hcfg.Column or ((cols == 2) and (((gbCount - 1) % 2) + 1) or 1)
            local title = tostring(hcfg.Title or "Section")
            local gb = sTab:CreateGroupbox({
                Name = title,
                Icon = resolveIcon(title, 92401939426051),
                Column = col,
                Style = 1,
            }, "nsmw_gb_" .. tostring(tabCount) .. "_" .. tostring(gbCount))
            local body = waitGbBody(gb)
            local wrapped = wrapGroupbox(function() return gb end, ctx)
            wrapped.StarlightGroupbox = gb
            wrapped.ChildContainer = body
            wrapped.Content = body
            return wrapped
        end

        return tabObj
    end

    function Window:ShowTab(_tab) end

    function Window:SetVisible(vis)
        self.Open = vis and true or false
        local gui = self.ScreenGui or findStarlightGui()
        if gui then
            self.ScreenGui = gui
            pcall(function() gui.Enabled = self.Open end)
        end
        if floatToggle then pcall(floatToggle.sync, self.Open) end
        return self
    end

    function Window:SetOpen(open, _noAnim)
        return self:SetVisible(open)
    end

    function Window:SetSize(_sz) return self end
    function Window:SetPosition(_pos) return self end

    function Window:Remove()
        self.Open = false
        if keyConn then pcall(function() keyConn:Disconnect() end); keyConn = nil end
        for _, cn in ipairs(zConns) do pcall(function() cn:Disconnect() end) end
        zConns = {}
        if floatToggle then pcall(floatToggle.destroy); floatToggle = nil end
        if G and G._NSMW_STARLIGHT == Starlight then G._NSMW_STARLIGHT = nil end
        pcall(function() Starlight:Destroy() end)
        pcall(stripHeavyBlur)
    end

    return Window, { mobile = mobile, width = w, height = h }
end

function UI.fit(_Window) end
function UI.tabs(_Window, _tabs, _env) return function() end end

local function bullets(lines)
    local out = {}
    for _, line in ipairs(lines or {}) do out[#out + 1] = "- " .. tostring(line) end
    return table.concat(out, "\n")
end

local function copyInvite()
    local ok = pcall(function()
        if setclipboard then setclipboard("discord.gg/nsmw") end
    end)
    if UI.notify then
        UI.notify("Discord", ok and "Copied discord.gg/nsmw to clipboard" or "discord.gg/nsmw", 2.5)
    end
end

function UI.about(tab, spec)
    spec = spec or {}
    local col2 = (tab.Columns == 2) and 2 or 1

    -- Column 1: Interface Keybind + Hub Info
    local iface = tab:CollapsingHeader({ Title = "Interface & Keybind", Column = 1, Open = true })
    local sGb = iface.StarlightGroupbox
    local star = tab.Starlight
    if sGb and star then
        local okL, bindLbl = pcall(function()
            return sGb:CreateLabel({ Name = "Toggle Menu Keybind" }, "nsmw_keybind_lbl")
        end)
        if okL and bindLbl then
            task.spawn(function()
                local deadline = os.clock() + 2
                while not bindLbl.Instance and os.clock() < deadline do task.wait(0.03) end
                if not bindLbl.Instance then return end
                pcall(function()
                    bindLbl:AddBind({
                        CurrentValue = PREFS.keybind,
                        WindowSetting = false,
                        Callback = function() end,
                        OnChangedCallback = function(newKey)
                            local k = typeof(newKey) == "EnumItem" and newKey.Name
                                or tostring(newKey or ""):gsub("^Enum%.KeyCode%.", "")
                            local okKey, kc = pcall(function() return Enum.KeyCode[k] end)
                            if okKey and kc then
                                PREFS.keybind = k
                                savePrefs(PREFS)
                                if UI.notify then
                                    UI.notify("Keybind Saved", "Press " .. k .. " to show or hide menu", 2.5)
                                end
                            end
                        end,
                    }, "nsmw_keybind_bind")
                end)
            end)
        end
    end
    iface:Label({ Text = "Click the bind box above and press any key (saved across all games). Ctrl+U also toggles." })
    iface:InputText({
        Label = "Custom Logo ID",
        PlaceHolder = "Roblox Image Asset ID (e.g. 123456789)...",
        Value = PREFS.logo and tostring(PREFS.logo) or "",
        Callback = function(_, raw)
            local digits = tostring(raw or ""):match("%d+")
            local id = digits and tonumber(digits) or nil
            PREFS.logo = id
            savePrefs(PREFS)
            applyWindowLogo(findStarlightGui(), id or tonumber(UI.LOGO_ID))
            if UI.notify then
                UI.notify("Logo Updated", id and ("Applied asset " .. tostring(id)) or "Reset to Roblox logo", 2.5)
            end
        end,
    })

    local info = tab:CollapsingHeader({ Title = "discord.gg/nsmw  ·  " .. tostring(spec.game or "Hub"), Column = 1, Open = true })
    info:Label({ Text = "by natsyn\n" .. tostring(spec.tagline or "") .. "\n" .. tostring(spec.build or "") })

    local what = tab:CollapsingHeader({ Title = "What it does", Column = 1, Open = true })
    what:Label({ Text = bullets(spec.what) })

    -- Column 2: Lightweight Theme Selector (avoids 3,500+ colorpicker popup instances) + Notes + Community
    local thSec = tab:CollapsingHeader({ Title = "Theme", Column = col2, Open = true })
    thSec:Combo({
        Label = "Starlight Theme",
        Items = STARLIGHT_THEMES,
        Selected = PREFS.theme or "Starlight",
        Callback = function(_, picked)
            local name = tostring(picked or "Starlight")
            PREFS.theme = name
            savePrefs(PREFS)
            if star and type(star.SetTheme) == "function" then
                pcall(function() star:SetTheme(name) end)
            end
            task.defer(stripHeavyBlur)
        end,
    })

    if spec.notes and #spec.notes > 0 then
        local notes = tab:CollapsingHeader({ Title = "Good to know", Column = col2, Open = true })
        notes:Label({ Text = bullets(spec.notes) })
    end

    local comm = tab:CollapsingHeader({ Title = "Community", Column = col2, Open = true })
    comm:Label({ Text = "Discord: discord.gg/nsmw" })
    comm:Button({ Text = "Copy Discord invite", Callback = copyInvite })
end

-- ── Shared Starlight-Matched Floating HUD (Desktop + Mobile-First) ───────────

local HUD_FONT_REG  = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)
local HUD_FONT_SEMI = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.SemiBold)
local HUD_FONT_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local HUD_FONT_EXTR = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local HUD_TW        = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local HUD_COL = {
    bg      = Color3.fromRGB(16, 19, 27),
    hdr     = Color3.fromRGB(20, 24, 34),
    surface = Color3.fromRGB(26, 31, 44),
    border  = Color3.fromRGB(36, 43, 60),
    divider = Color3.fromRGB(28, 34, 48),
    textHi  = Color3.fromRGB(241, 245, 252),
    text    = Color3.fromRGB(198, 208, 224),
    muted   = Color3.fromRGB(118, 132, 158),
    accent  = Color3.fromRGB(96, 165, 250),
}

local function hudMk(cls, props, parent)
    local inst = Instance.new(cls)
    if props then for k, v in pairs(props) do inst[k] = v end end
    if parent then inst.Parent = parent end
    return inst
end

function UI.hud(spec)
    spec = spec or {}
    local pg = LP and LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return nil end

    local guiName = tostring(spec.name or "NSMW_HUD")
    local old = pg:FindFirstChild(guiName)
    if old then pcall(function() old:Destroy() end) end

    local mobile = UI.isMobile()
    local vp = viewport()
    local cardW = mobile and math.clamp(math.floor(vp.X - 24), 286, 360) or math.clamp(spec.width or 428, 360, 480)
    local defaultPos = mobile
        and UDim2.new(0.5, 0, 0, 56)
        or UDim2.new(0.5, 0, 0, 12)

    local sg = hudMk("ScreenGui", {
        Name = guiName,
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 60,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, pg)
    pcall(function()
        sg:SetAttribute("UiWith", "Scope ShotCutscene GunGame SleighRun SleighEnding SleighIntro")
    end)

    local holder = hudMk("Frame", {
        Name = "HudHolder",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = defaultPos,
        Size = UDim2.fromOffset(cardW, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        Visible = spec.visible ~= false,
    }, sg)

    hudMk("ImageLabel", {
        Name = "Shadow",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, 30, 1, 30),
        ZIndex = 0,
        Image = "rbxassetid://6015897843",
        ImageColor3 = Color3.new(0, 0, 0),
        ImageTransparency = 0.42,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(49, 49, 450, 450),
    }, holder)

    local card = hudMk("Frame", {
        Name = "Card",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = HUD_COL.bg,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 2,
    }, holder)
    hudMk("UICorner", { CornerRadius = UDim.new(0, 10) }, card)
    hudMk("UIStroke", { Color = HUD_COL.border, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
    hudMk("UIListLayout", { Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, card)

    -- Header bar (draggable on touch + mouse)
    local hdrH = mobile and 34 or 32
    local hdr = hudMk("Frame", {
        Name = "Header",
        Size = UDim2.new(1, 0, 0, hdrH),
        BackgroundColor3 = HUD_COL.hdr,
        BorderSizePixel = 0,
        LayoutOrder = 1,
        ZIndex = 3,
    }, card)

    local statusPill = hudMk("Frame", {
        Size = UDim2.fromOffset(mobile and 66 or 70, 20),
        Position = UDim2.new(0, 8, 0.5, -10),
        BackgroundColor3 = HUD_COL.surface,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, hdr)
    hudMk("UICorner", { CornerRadius = UDim.new(0, 6) }, statusPill)
    local stStroke = hudMk("UIStroke", { Color = HUD_COL.accent, Transparency = 0.55, Thickness = 1 }, statusPill)

    local stDot = hudMk("Frame", {
        Size = UDim2.fromOffset(6, 6),
        Position = UDim2.new(0, 7, 0.5, -3),
        BackgroundColor3 = HUD_COL.accent,
        BorderSizePixel = 0,
        ZIndex = 5,
    }, statusPill)
    hudMk("UICorner", { CornerRadius = UDim.new(1, 0) }, stDot)

    local stLbl = hudMk("TextLabel", {
        Size = UDim2.new(1, -16, 1, 0),
        Position = UDim2.fromOffset(15, 0),
        BackgroundTransparency = 1,
        FontFace = HUD_FONT_EXTR,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = HUD_COL.accent,
        Text = tostring(spec.status or "READY"),
        ZIndex = 5,
    }, statusPill)

    local titleLbl = hudMk("TextLabel", {
        Size = UDim2.new(1, mobile and -162 or -178, 1, 0),
        Position = UDim2.fromOffset(mobile and 80 or 84, 0),
        BackgroundTransparency = 1,
        FontFace = HUD_FONT_SEMI,
        TextSize = mobile and 11 or 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextColor3 = HUD_COL.textHi,
        Text = tostring(spec.title or "discord.gg/nsmw"),
        ZIndex = 4,
    }, hdr)

    local metricLbl = hudMk("TextLabel", {
        Size = UDim2.fromOffset(mobile and 52 or 62, hdrH),
        Position = UDim2.new(1, mobile and -84 or -92, 0, 0),
        BackgroundTransparency = 1,
        FontFace = HUD_FONT_BOLD,
        TextSize = mobile and 11 or 12,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextColor3 = HUD_COL.accent,
        Text = "",
        ZIndex = 4,
    }, hdr)

    local miniBtn = hudMk("TextButton", {
        Size = UDim2.fromOffset(mobile and 24 or 22, mobile and 24 or 22),
        Position = UDim2.new(1, mobile and -30 or -28, 0.5, mobile and -12 or -11),
        BackgroundColor3 = HUD_COL.surface,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 5,
    }, hdr)
    hudMk("UICorner", { CornerRadius = UDim.new(0, 6) }, miniBtn)
    local mbH = hudMk("Frame", {
        Size = UDim2.fromOffset(8, 1.5),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        BackgroundColor3 = HUD_COL.text,
        BorderSizePixel = 0,
        ZIndex = 6,
    }, miniBtn)
    local mbV = hudMk("Frame", {
        Size = UDim2.fromOffset(1.5, 8),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        BackgroundColor3 = HUD_COL.text,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 6,
    }, miniBtn)
    hudMk("UICorner", { CornerRadius = UDim.new(1, 0) }, mbH)
    hudMk("UICorner", { CornerRadius = UDim.new(1, 0) }, mbV)

    -- 2px Progress Accent Bar
    local progTrack = hudMk("Frame", {
        Size = UDim2.new(1, 0, 0, 2),
        BackgroundColor3 = HUD_COL.divider,
        BorderSizePixel = 0,
        LayoutOrder = 2,
        ZIndex = 3,
    }, card)
    local progFill = hudMk("Frame", {
        Size = UDim2.new(0.15, 0, 1, 0),
        BackgroundColor3 = HUD_COL.accent,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, progTrack)

    -- Collapsible Body
    local body = hudMk("Frame", {
        Name = "Body",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = 3,
        ZIndex = 3,
    }, card)
    hudMk("UIPadding", {
        PaddingLeft = UDim.new(0, 10),
        PaddingRight = UDim.new(0, 10),
        PaddingTop = UDim.new(0, 6),
        PaddingBottom = UDim.new(0, 8),
    }, body)
    hudMk("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, body)

    -- 4-column micro-stat strip
    local statCount = tonumber(spec.statCount) or 4
    local statsRow = hudMk("Frame", {
        Size = UDim2.new(1, 0, 0, mobile and 28 or 26),
        BackgroundTransparency = 1,
        LayoutOrder = 1,
        ZIndex = 3,
    }, body)
    local statCells = {}
    for i = 1, statCount do
        local col = hudMk("Frame", {
            Size = UDim2.new(1 / statCount, 0, 1, 0),
            Position = UDim2.new((i - 1) / statCount, 0, 0, 0),
            BackgroundTransparency = 1,
            ZIndex = 3,
        }, statsRow)
        if i > 1 then
            hudMk("Frame", {
                Size = UDim2.fromOffset(1, 16),
                Position = UDim2.new(0, 0, 0.5, -8),
                BackgroundColor3 = HUD_COL.divider,
                BorderSizePixel = 0,
                ZIndex = 4,
            }, col)
        end
        local kLbl = hudMk("TextLabel", {
            Size = UDim2.new(1, -8, 0, 10),
            Position = UDim2.fromOffset(i > 1 and 6 or 0, 0),
            BackgroundTransparency = 1,
            FontFace = HUD_FONT_BOLD,
            TextSize = 8,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextColor3 = HUD_COL.muted,
            Text = "",
            ZIndex = 4,
        }, col)
        local vLbl = hudMk("TextLabel", {
            Size = UDim2.new(1, -8, 0, 15),
            Position = UDim2.fromOffset(i > 1 and 6 or 0, 10),
            BackgroundTransparency = 1,
            FontFace = HUD_FONT_SEMI,
            TextSize = mobile and 11 or 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextColor3 = HUD_COL.textHi,
            Text = "--",
            ZIndex = 4,
        }, col)
        statCells[i] = { k = kLbl, v = vLbl }
    end

    -- Optional interactive chip grid (8x1 on desktop, 4x2 on mobile so zero overflow!)
    local chipObjs = {}
    if type(spec.chips) == "table" and #spec.chips > 0 then
        local perRow = mobile and 4 or #spec.chips
        local rows = math.ceil(#spec.chips / perRow)
        local gap = 4
        local chipH = mobile and 22 or 19
        local chipW = math.floor((cardW - 20 - (perRow - 1) * gap) / perRow)
        local chipGrid = hudMk("Frame", {
            Size = UDim2.new(1, 0, 0, rows * chipH + (rows - 1) * gap),
            BackgroundTransparency = 1,
            LayoutOrder = 2,
            ZIndex = 3,
        }, body)
        hudMk("UIGridLayout", {
            CellSize = UDim2.fromOffset(chipW, chipH),
            CellPadding = UDim2.fromOffset(gap, gap),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, chipGrid)

        for id, label in ipairs(spec.chips) do
            local btn = hudMk("TextButton", {
                BackgroundColor3 = HUD_COL.surface,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                FontFace = HUD_FONT_BOLD,
                TextSize = mobile and 9 or 8,
                TextColor3 = HUD_COL.muted,
                Text = tostring(label),
                LayoutOrder = id,
                ZIndex = 4,
            }, chipGrid)
            hudMk("UICorner", { CornerRadius = UDim.new(0, 5) }, btn)
            local cs = hudMk("UIStroke", { Color = HUD_COL.border, Thickness = 1 }, btn)
            btn.Activated:Connect(function()
                if type(spec.onChipClick) == "function" then pcall(spec.onChipClick, id) end
            end)
            chipObjs[id] = { btn = btn, stroke = cs }
        end
    end

    -- Clean footer verdict / status bar
    local foot = hudMk("Frame", {
        Size = UDim2.new(1, 0, 0, 18),
        BackgroundTransparency = 1,
        LayoutOrder = 3,
        ZIndex = 3,
    }, body)
    hudMk("Frame", {
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = HUD_COL.divider,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, foot)
    local fTag = hudMk("TextLabel", {
        Size = UDim2.fromOffset(52, 16),
        Position = UDim2.fromOffset(0, 3),
        BackgroundTransparency = 1,
        FontFace = HUD_FONT_EXTR,
        TextSize = 8,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = HUD_COL.muted,
        Text = tostring(spec.footerTag or "STATUS"),
        ZIndex = 4,
    }, foot)
    local fLbl = hudMk("TextLabel", {
        Size = UDim2.new(1, -54, 0, 16),
        Position = UDim2.fromOffset(54, 3),
        BackgroundTransparency = 1,
        FontFace = HUD_FONT_SEMI,
        TextSize = mobile and 10 or 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextColor3 = HUD_COL.text,
        Text = "",
        ZIndex = 4,
    }, foot)

    local collapsed = false
    miniBtn.Activated:Connect(function()
        collapsed = not collapsed
        body.Visible = not collapsed
        mbV.Visible = collapsed
    end)

    -- Touch + Mouse Drag on Header
    local conns = {}
    local dragging, dragStart, startPos = false, nil, nil
    local function isP(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
    local function isM(i) return i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch end
    hdr.InputBegan:Connect(function(inp)
        if isP(inp) then dragging = true; dragStart = inp.Position; startPos = holder.Position end
    end)
    conns[#conns + 1] = UserInputService.InputChanged:Connect(function(inp)
        if dragging and isM(inp) and dragStart and startPos then
            local d = inp.Position - dragStart
            holder.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    conns[#conns + 1] = UserInputService.InputEnded:Connect(function(inp)
        if dragging and isP(inp) then dragging = false end
    end)

    local hud = { ScreenGui = sg, Holder = holder }

    function hud:SetVisible(v)
        holder.Visible = v and true or false
    end
    function hud:SetStatus(txt, col)
        local c = col or HUD_COL.accent
        stLbl.Text = tostring(txt or "")
        stLbl.TextColor3 = c
        stDot.BackgroundColor3 = c
        stStroke.Color = c
    end
    function hud:SetTitle(txt)
        titleLbl.Text = tostring(txt or "")
    end
    function hud:SetMetric(txt, col)
        metricLbl.Text = tostring(txt or "")
        if col then metricLbl.TextColor3 = col end
    end
    function hud:SetProgress(alpha, col)
        local a = math.clamp(tonumber(alpha) or 0, 0.04, 1)
        TweenService:Create(progFill, HUD_TW, { Size = UDim2.new(a, 0, 1, 0) }):Play()
        if col then progFill.BackgroundColor3 = col end
    end
    function hud:SetStats(items)
        for i, cell in ipairs(statCells) do
            local it = items and items[i]
            if it then
                cell.k.Text = tostring(it.label or "")
                cell.v.Text = tostring(it.value or "--")
                cell.v.TextColor3 = it.color or HUD_COL.textHi
            end
        end
    end
    function hud:SetFooter(tag, txt, col)
        if tag ~= nil then
            fTag.Text = tostring(tag)
            fTag.TextColor3 = col or HUD_COL.muted
        end
        fLbl.Text = tostring(txt or "")
        fLbl.TextColor3 = col or HUD_COL.text
    end
    function hud:SetChips(states)
        for id, ch in ipairs(chipObjs) do
            local st = states and states[id]
            if st == "auto" then
                ch.btn.BackgroundColor3 = Color3.fromRGB(16, 46, 62)
                ch.btn.TextColor3 = Color3.fromRGB(125, 211, 252)
                ch.stroke.Color = Color3.fromRGB(56, 189, 248)
            elseif st == "manual" then
                ch.btn.BackgroundColor3 = Color3.fromRGB(52, 39, 16)
                ch.btn.TextColor3 = Color3.fromRGB(253, 224, 71)
                ch.stroke.Color = Color3.fromRGB(245, 158, 11)
            else
                ch.btn.BackgroundColor3 = HUD_COL.surface
                ch.btn.TextColor3 = HUD_COL.muted
                ch.stroke.Color = HUD_COL.border
            end
        end
    end
    function hud:ResetPosition()
        holder.Position = defaultPos
    end
    function hud:Destroy()
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        conns = {}
        pcall(function() sg:Destroy() end)
    end

    return hud
end

cleanupLegacyImGui()
if type(getgenv) == "function" then
    local g = getgenv()
    if type(g) == "table" then
        g.NSMW_UI = UI
        if type(g.ImGui) ~= "table" or not g.ImGui._nsmwShim then
            g.ImGui = makeImGuiShim()
        end
    end
end

return UI
