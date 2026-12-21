local accPresets = {
    { name = "Dominus Empyreus", id = 21070012 },
    { name = "Dominus Frigidus", id = 48545806 },
    { name = "Dominus Aureus", id = 138932314 },
    { name = "Domino Crown", id = 1031429 },
    { name = "Valkyrie Helm", id = 1365767 },
    { name = "Violet Valkyrie", id = 1402432199 },
    { name = "Ice Valkyrie", id = 4390891467 },
    { name = "Blackvalk", id = 124730194 },
    { name = "Sparkle Fedora", id = 1285307 },
    { name = "Bluesteel Fedora", id = 98346834 },
    { name = "Clockwork Shades", id = 11748356 },
    { name = "Fiery Horns", id = 215718515 },
}

return function(S, char)
    local Players = game:GetService("Players")
    local api = {}
    S.addedAccs, S.accBase = {}, {}
    local rig, rigType, label, copied, leg, pending, head
    local extras, hidden, moved, colors, created = {}, {}, {}, {}, {}
    local revision = 0

    local function positiveId(text)
        local n = text and text:match("^%d+$") and tonumber(text)
        return n and n > 0 and n < 2 ^ 53 and n or nil
    end

    local function hide(part)
        if hidden[part] == nil then
            hidden[part] = part.Transparency
        end
        part.Transparency = 1
    end

    local function add(obj, parent)
        table.insert(created, obj)
        obj.Parent = parent
    end

    local function undo()
        for _, obj in ipairs(created) do
            obj:Destroy()
        end
        for obj, parent in pairs(moved) do
            if parent.Parent and not obj.Parent then
                pcall(function()
                    obj.Parent = parent
                end)
            end
        end
        for part, color in pairs(colors) do
            if part.Parent then
                part.Color = color
            end
        end
        for part, transparency in pairs(hidden) do
            if part.Parent then
                part.Transparency = transparency
            end
        end
        table.clear(created)
        table.clear(moved)
        table.clear(colors)
        table.clear(hidden)
        table.clear(S.addedAccs)
        table.clear(S.accBase)
    end

    local function attach(source, extra)
        local obj = source:Clone()
        local handle = obj:FindFirstChild("Handle")
        if not handle or not handle:IsA("BasePart") or handle:FindFirstChildOfClass("WrapLayer") then
            obj:Destroy()
            return false
        end
        local att = handle:FindFirstChildOfClass("Attachment")
        local target = rig.Head
        local c0, c1 = obj.AttachmentPoint, CFrame.new(0, target.Size.Y / 2, 0)
        if att then
            for _, part in ipairs(rig:GetChildren()) do
                local match = part:IsA("BasePart") and part:FindFirstChild(att.Name)
                if match and match:IsA("Attachment") then
                    target, c0, c1 = part, att.CFrame, match.CFrame
                    break
                end
            end
        end
        for _, d in ipairs(obj:GetDescendants()) do
            if d:IsA("LuaSourceContainer") or d.Name == "AccessoryWeld" then
                d:Destroy()
            elseif d:IsA("BasePart") then
                d.CanCollide, d.CanTouch, d.CanQuery = false, false, false
                d.Massless, d.Anchored = true, false
            end
        end
        local w = Instance.new("Weld")
        w.Name, w.Part0, w.Part1 = "AccessoryWeld", handle, target
        w.C0, w.C1, w.Parent = c0, c1, handle
        add(obj, rig)
        if extra then
            local mesh = handle:FindFirstChildOfClass("SpecialMesh")
            S.accBase[obj] = { c1 = c1, meshScale = mesh and mesh.Scale, partSize = handle.Size }
            table.insert(S.addedAccs, obj)
        end
        return true
    end

    local function isClothing(obj)
        return obj:IsA("Clothing") or obj:IsA("ShirtGraphic")
    end

    local function copyLook(model)
        for _, obj in ipairs(rig:GetChildren()) do
            if obj:IsA("Accoutrement") or isClothing(obj) then
                moved[obj], obj.Parent = rig, nil
            elseif obj:IsA("BasePart") then
                local src = model:FindFirstChild(obj.Name)
                if src and src:IsA("BasePart") and obj.Name ~= "HumanoidRootPart" then
                    colors[obj], obj.Color = obj.Color, src.Color
                end
            end
        end
        for _, obj in ipairs(model:GetChildren()) do
            if obj:IsA("Accoutrement") then
                attach(obj, false)
            elseif isClothing(obj) then
                add(obj:Clone(), rig)
            end
        end
        local face = model.Head:FindFirstChildOfClass("Decal")
        local old = rig.Head:FindFirstChildOfClass("Decal")
        if old then
            moved[old], old.Parent = rig.Head, nil
        end
        if face then
            add(face:Clone(), rig.Head)
        end
    end

    local function showLeg(model)
        if rigType == Enum.HumanoidRigType.R6 then
            for _, mesh in ipairs(model:GetChildren()) do
                if mesh:IsA("CharacterMesh") and mesh.BodyPart == Enum.BodyPart.RightLeg then
                    for _, old in ipairs(rig:GetChildren()) do
                        if old:IsA("CharacterMesh") and old.BodyPart == mesh.BodyPart then
                            moved[old], old.Parent = rig, nil
                        end
                    end
                    add(mesh:Clone(), rig)
                    return
                end
            end
            error("Korblox R6 mesh unavailable", 0)
        end
        for _, name in ipairs({ "RightUpperLeg", "RightLowerLeg", "RightFoot" }) do
            local original = rig:FindFirstChild(name)
            assert(original and model:FindFirstChild(name), "Missing " .. name)
            local part = model[name]:Clone()
            for _, child in ipairs(part:GetChildren()) do
                if not child:IsA("SurfaceAppearance") then
                    child:Destroy()
                end
            end
            part.Name = "NSMW_" .. name
            part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
            part.Massless, part.Anchored, part.CFrame = true, false, original.CFrame
            local weld = Instance.new("WeldConstraint")
            weld.Part0, weld.Part1, weld.Parent = original, part, part
            add(part, rig)
            hide(original)
        end
    end

    local function hideHead()
        hide(rig.Head)
        for _, child in ipairs(rig.Head:GetChildren()) do
            if child:IsA("Decal") then
                hide(child)
            end
        end
    end

    local function render()
        if not rigType or S.dead then
            return
        end
        if copied and copied.kind == rigType then
            copyLook(copied.model)
        end
        if S.cfg.korblox and leg and leg.kind == rigType then
            showLeg(leg.model)
        end
        for _, item in ipairs(extras) do
            attach(item.obj, true)
        end
        if S.applyLastAccOffset then
            S.applyLastAccOffset()
        end
        if S.cfg.headless then
            hideHead()
        end
    end

    local function build(desc, kind)
        return Players:CreateHumanoidModelFromDescriptionAsync(desc, kind)
    end

    function api.refresh(force)
        if S.dead then
            return false, "unloaded"
        end
        local current = char()
        local hum = current and current:FindFirstChildOfClass("Humanoid")
        local kind = hum and current:FindFirstChild("Head") and hum.RigType
        local currentHead = kind and current.Head
        if current == rig and kind == rigType and head == currentHead and not force then
            if kind and S.cfg.headless then
                hideHead()
            end
            return true
        end
        rig, rigType, head = current, kind, currentHead
        revision += 1
        local ticket = revision
        if label then
            label:set_text(kind and kind.Name or "Waiting for character")
        end
        if not kind then
            undo()
            return false, "Waiting for character"
        end
        local function prepare(entry)
            if entry.kind == kind then
                return true
            end
            local ok, model = pcall(build, entry.desc, kind)
            if ticket ~= revision or current ~= char() or S.dead then
                if ok then
                    model:Destroy()
                end
                return false
            end
            if not ok then
                return false
            end
            if entry.model then
                entry.model:Destroy()
            end
            entry.kind, entry.model = kind, model
            return true
        end
        local ready = not copied or prepare(copied)
        if ticket ~= revision then
            return false, "Cancelled"
        end
        if S.cfg.korblox then
            if not leg then
                leg = { desc = Instance.new("HumanoidDescription") }
                leg.desc.RightLeg = 139607718
            end
            ready = prepare(leg) and ready
        end
        if ticket ~= revision or current ~= char() or S.dead then
            return false, "Cancelled"
        end
        undo()
        local ok, err = pcall(render)
        if not ok then
            undo()
            return false, tostring(err)
        end
        return ready, ready and kind.Name or "Could not load avatar assets"
    end

    local function applyKorblox(on)
        S.cfg.korblox = on
        return api.refresh(true)
    end
    local function applyHeadless(on)
        S.cfg.headless = on
        return api.refresh(true)
    end
    local function equipAssetId(input)
        local raw = tostring(input):match("^%s*(.-)%s*$")
        local path = raw:match("^https://www%.roblox%.com/catalog/(.+)$")
        local id = positiveId(raw)
            or positiveId(raw:match("^rbxassetid://(%d+)$"))
            or positiveId(path and path:match("^[^/?#]+"))
        if not id then
            return false, "Invalid accessory ID"
        end
        for _, item in ipairs(extras) do
            if item.id == id then
                return false, "Already equipped"
            end
        end
        api.refresh()
        if not rigType then
            return false, "Waiting for character"
        end
        local ticket = revision
        local ok, objects = pcall(function()
            return game:GetObjects("rbxassetid://" .. id)
        end)
        if not ok or type(objects) ~= "table" then
            return false, "Could not load accessory " .. id
        end
        for _, item in ipairs(extras) do
            if item.id == id then
                for _, obj in ipairs(objects) do
                    obj:Destroy()
                end
                return false, "Already equipped"
            end
        end
        local added = false
        for _, obj in ipairs(objects) do
            if
                not added
                and not S.dead
                and ticket == revision
                and rig == char()
                and obj:IsA("Accoutrement")
                and attach(obj, true)
            then
                table.insert(extras, { id = id, obj = obj })
                added = true
            else
                obj:Destroy()
            end
        end
        return added, added and ("Equipped " .. id) or "Expected a rigid accessory or hat"
    end
    local function clearAddedAccessories()
        local count = #extras
        for _, item in ipairs(extras) do
            item.obj:Destroy()
        end
        table.clear(extras)
        api.refresh(true)
        return count
    end
    local function discard(entry)
        if entry then
            entry.desc:Destroy()
            if entry.model then
                entry.model:Destroy()
            end
        end
    end
    local function morphToUser(input)
        local raw = tostring(input):match("^%s*@?([%w_]+)%s*$")
        if not raw or #raw > 20 then
            return false, "Enter username or UserId"
        end
        api.refresh()
        if not rigType then
            return false, "Waiting for character"
        end
        local token, kind, target = {}, rigType, rig
        pending = token
        local ok, desc = pcall(function()
            local uid = raw:match("^%d+$") and assert(positiveId(raw)) or Players:GetUserIdFromNameAsync(raw)
            return Players:GetHumanoidDescriptionFromUserIdAsync(uid)
        end)
        if not ok then
            return false, "Cannot load profile: " .. raw
        end
        local loaded, model = pcall(build, desc, kind)
        if not loaded or pending ~= token or S.dead or target ~= char() or kind ~= rigType then
            desc:Destroy()
            if loaded then
                model:Destroy()
            end
            return false, loaded and "Cancelled" or "Could not build " .. kind.Name .. " avatar"
        end
        discard(copied)
        copied = { desc = desc, kind = kind, model = model }
        local applied, message = api.refresh(true)
        return applied, applied and ("Copied " .. raw .. " · " .. kind.Name) or message
    end
    local function restoreAvatar()
        pending = nil
        discard(copied)
        copied = nil
        local ok, msg = api.refresh(true)
        return ok, ok and "Original outfit restored" or msg
    end
    function api.unload()
        revision += 1
        pending = nil
        undo()
        discard(copied)
        discard(leg)
        for _, item in ipairs(extras) do
            item.obj:Destroy()
        end
    end
    api.applyKorblox, api.applyHeadless = applyKorblox, applyHeadless
    api.equipAssetId, api.clearAddedAccessories = equipAssetId, clearAddedAccessories
    api.morphToUser, api.restoreAvatar = morphToUser, restoreAvatar
    function api.controls(avatarTab, toast)
        local gBody = avatarTab:create_group("Body Cosmetics", "left")
        label = gBody:create_label({ title = "Local rig", text = "Waiting for character" })
        api.refresh(true)
        local function bodyToggle(key, title, apply)
            S.uiChk[key] = gBody:create_toggle({
                bind_id = key,
                title = title,
                default = S.cfg[key] == true,
                callback = function(on)
                    local ok, msg = apply(on)
                    if not ok then
                        toast(msg)
                    end
                end,
            })
        end
        bodyToggle("korblox", "Korblox Right Leg", applyKorblox)
        bodyToggle("headless", "Headless Head", applyHeadless)

        local gMorph = avatarTab:create_group("Avatar Morph", "left")
        gMorph:create_label({
            title = "Local preview",
            text = "Classic clothing, face decals, skin colors and rigid accessories. Keeps your rig.",
        })
        local morphInput = ""
        gMorph:create_textbox(nil, {
            title = "Username / UserId",
            placeholder = "Builderman or 156",
            callback = function(v)
                morphInput = tostring(v or "")
            end,
        })
        gMorph:create_button(nil, {
            title = "Copy Avatar",
            button_text = "Copy",
            callback = function()
                local _, m = morphToUser(morphInput)
                toast(m)
            end,
        })
        gMorph:create_button(nil, {
            title = "Restore Avatar",
            button_text = "Reset",
            callback = function()
                local _, m = restoreAvatar()
                toast(m)
            end,
        })

        local gAcc = avatarTab:create_group("Accessories", "right")
        local accInput, accNames, accByName = "", {}, {}
        for _, p in ipairs(accPresets) do
            accNames[#accNames + 1] = p.name
            accByName[p.name] = p.id
        end
        local selAcc = accNames[1]
        gAcc:create_dropdown(nil, {
            title = "Limited Preset",
            options = accNames,
            default = selAcc,
            callback = function(v)
                selAcc = v
            end,
        })
        gAcc:create_button(nil, {
            title = "Equip Preset",
            button_text = "Equip",
            callback = function()
                local _, m = equipAssetId(accByName[selAcc])
                toast(selAcc .. ": " .. m)
            end,
        })
        gAcc:create_textbox(nil, {
            title = "Accessory ID / catalog URL",
            placeholder = "21070012",
            callback = function(v)
                accInput = tostring(v or "")
            end,
        })
        gAcc:create_button(nil, {
            title = "Equip Asset ID",
            button_text = "Equip",
            callback = function()
                local _, m = equipAssetId(accInput)
                toast(m)
            end,
        })
        gAcc:create_button(nil, {
            title = "Remove Added",
            button_text = "Clear",
            callback = function()
                toast("removed " .. tostring(clearAddedAccessories()) .. " accessories")
            end,
        })
        return gMorph, gAcc
    end
    return api
end
