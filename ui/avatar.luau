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
    local rig, rigType, label, copied, leg, legLeft, pending, head
    local extras, hidden, moved, colors, created = {}, {}, {}, {}, {}
    local revision = 0
    local accXf = { x = 0, y = 0, z = 0, scale = 1, yaw = 0 }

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

    local function showLeg(model, isLeft)
        if rigType == Enum.HumanoidRigType.R6 then
            local wantPart = isLeft and Enum.BodyPart.LeftLeg or Enum.BodyPart.RightLeg
            for _, mesh in ipairs(model:GetChildren()) do
                if mesh:IsA("CharacterMesh") and mesh.BodyPart == wantPart then
                    for _, old in ipairs(rig:GetChildren()) do
                        if old:IsA("CharacterMesh") and old.BodyPart == mesh.BodyPart then
                            moved[old], old.Parent = rig, nil
                        end
                    end
                    add(mesh:Clone(), rig)
                    return
                end
            end
            error((isLeft and "Left " or "") .. "Korblox R6 mesh unavailable", 0)
        end
        local limbs = isLeft and { "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }
            or { "RightUpperLeg", "RightLowerLeg", "RightFoot" }
        for _, name in ipairs(limbs) do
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

    local function applyAccTransform(targetObj)
        local obj = targetObj or S.addedAccs[#S.addedAccs]
        if not obj or not obj.Parent then
            return
        end
        local base = S.accBase[obj]
        local handle = obj:FindFirstChild("Handle")
        if not base or not handle then
            return
        end
        local weld = handle:FindFirstChild("AccessoryWeld")
        if weld and weld:IsA("Weld") and base.c1 then
            local rot = CFrame.Angles and CFrame.Angles(0, math.rad(accXf.yaw or 0), 0) or CFrame.new(0, 0, 0)
            pcall(function()
                weld.C1 = base.c1 * CFrame.new(accXf.x or 0, accXf.y or 0, accXf.z or 0) * rot
            end)
        end
        local sc = math.clamp(tonumber(accXf.scale) or 1, 0.3, 3.0)
        local mesh = handle:FindFirstChildOfClass("SpecialMesh")
        if mesh and base.meshScale then
            pcall(function()
                mesh.Scale = base.meshScale * sc
            end)
        elseif base.partSize then
            pcall(function()
                handle.Size = base.partSize * sc
            end)
        end
    end
    S.applyLastAccOffset = function()
        applyAccTransform()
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
            showLeg(leg.model, false)
        end
        if S.cfg.korbloxLeft and legLeft and legLeft.kind == rigType then
            showLeg(legLeft.model, true)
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
        if S.cfg.korbloxLeft then
            if not legLeft then
                legLeft = { desc = Instance.new("HumanoidDescription") }
                legLeft.desc.LeftLeg = 139607673
            end
            ready = prepare(legLeft) and ready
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
    local function applyKorbloxLeft(on)
        S.cfg.korbloxLeft = on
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
    local function removeLastAccessory()
        if #extras == 0 then
            return false, "No equipped accessories"
        end
        local item = table.remove(extras, #extras)
        if item and item.obj then
            item.obj:Destroy()
        end
        api.refresh(true)
        return true, "Removed last accessory"
    end
    local function cloneLastAccessory()
        if #extras == 0 then
            return false, "No accessory to clone"
        end
        if #extras >= 12 then
            return false, "Max 12 accessories reached"
        end
        local last = extras[#extras]
        if not (last and last.obj) then
            return false, "Accessory unavailable"
        end
        local copy = last.obj:Clone()
        if rig and attach(copy, true) then
            table.insert(extras, { id = last.id, obj = copy })
            applyAccTransform()
            return true, "Cloned accessory #" .. tostring(#extras)
        end
        copy:Destroy()
        return false, "Could not clone accessory"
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
        discard(legLeft)
        for _, item in ipairs(extras) do
            item.obj:Destroy()
        end
    end
    api.applyKorblox, api.applyKorbloxLeft, api.applyHeadless = applyKorblox, applyKorbloxLeft, applyHeadless
    api.equipAssetId, api.clearAddedAccessories = equipAssetId, clearAddedAccessories
    api.removeLastAccessory, api.cloneLastAccessory = removeLastAccessory, cloneLastAccessory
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
        bodyToggle("korbloxLeft", "Korblox Left Leg", applyKorbloxLeft)
        bodyToggle("headless", "Headless Head", applyHeadless)

        local gMorph = avatarTab:create_group("Avatar Morph", "left")
        gMorph:create_label({
            title = "Local preview",
            text = "Classic clothing, face decals, skin colors and rigid accessories. Keeps your rig.",
        })
        local serverList = {}
        local function serverPlayerNames()
            table.clear(serverList)
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= Players.LocalPlayer then
                    serverList[#serverList + 1] = p.Name
                end
            end
            if #serverList == 0 then
                serverList[1] = "(No other players)"
            end
            return serverList
        end
        local selPlayer = serverPlayerNames()[1]
        local ddSrv = gMorph:create_dropdown(nil, {
            title = "In-Server Player",
            options = serverList,
            default = selPlayer,
            callback = function(v)
                selPlayer = v
            end,
        })
        gMorph:create_button(nil, {
            title = "Copy In-Server Player",
            button_text = "Copy",
            callback = function()
                if not selPlayer or selPlayer == "(No other players)" then
                    toast("No player selected")
                    return
                end
                local _, m = morphToUser(selPlayer)
                toast(m)
            end,
        })
        gMorph:create_button(nil, {
            title = "Refresh Server Players",
            button_text = "Refresh",
            callback = function()
                local names = serverPlayerNames()
                selPlayer = names[1]
                if ddSrv and ddSrv.set_options then
                    pcall(function()
                        ddSrv:set_options(names)
                    end)
                end
                toast("Found " .. tostring(#names) .. " entries")
            end,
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
            title = "Clone Last Accessory",
            button_text = "+Clone",
            callback = function()
                local _, m = cloneLastAccessory()
                toast(m)
            end,
        })
        gAcc:create_button(nil, {
            title = "Remove Last Accessory",
            button_text = "Undo",
            callback = function()
                local _, m = removeLastAccessory()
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

        local gXf = avatarTab:create_group("Accessory Transform (Last)", "right")
        local function xfSlider(title, key, minV, maxV, defV)
            gXf:create_slider(nil, {
                title = title,
                min = minV,
                max = maxV,
                default = defV,
                decimals = 2,
                callback = function(v)
                    accXf[key] = v
                    applyAccTransform()
                end,
            })
        end
        xfSlider("Offset X", "x", -2, 2, 0)
        xfSlider("Offset Y", "y", -2, 2, 0)
        xfSlider("Offset Z", "z", -2, 2, 0)
        xfSlider("Scale", "scale", 0.3, 3.0, 1.0)
        xfSlider("Yaw Rotation", "yaw", -180, 180, 0)
        gXf:create_button(nil, {
            title = "Reset Transform",
            button_text = "Reset",
            callback = function()
                accXf.x, accXf.y, accXf.z, accXf.scale, accXf.yaw = 0, 0, 0, 1, 0
                applyAccTransform()
                toast("Accessory transform reset")
            end,
        })
        return gMorph, gAcc
    end
    return api
end
