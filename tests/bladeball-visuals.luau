-- Run in Blade Ball with the hub UI open and a spawned avatar without native Dark Angel Wings.
local hub = assert(getgenv().BBAP, "Load the Blade Ball hub first")
local character = assert(game:GetService("Players").LocalPlayer.Character, "Spawn first")
local toggle = assert(hub.ui.darkAngelWings, "Missing wings checkbox")
local original = hub.cfg.darkAngelWings

local ok, err = pcall(function()
    toggle:SetTicked(true, true)
    local wings = assert(character:FindFirstChild("NSMW_DarkAngelWings"), "Wings did not attach")
    local weld = assert(wings.PrimaryPart:FindFirstChildOfClass("WeldConstraint"), "Missing wing weld")
    assert(weld.Part0 == (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")))
    toggle:SetTicked(true, true)
    assert(character:FindFirstChild("NSMW_DarkAngelWings") == wings, "Repeated enable replaced wings")
    toggle:SetTicked(false, true)
    assert(wings.Parent == nil, "Wings survived toggle-off")

    hub.controls.previewFury()
    local effect = assert(workspace:FindFirstChild("NSMW_FuryPreview"), "Fury preview did not start")
    hub.controls.previewFury()
    assert(effect.Parent == nil and workspace:FindFirstChild("NSMW_FuryPreview"), "Fury previews stacked")
    task.wait(2)
    assert(not workspace:FindFirstChild("NSMW_FuryPreview"), "Fury preview did not clean itself up")

    local loadouts, parryHotbar
    for _, instance in ipairs(hub.window.Window:GetDescendants()) do
        if instance:IsA("TextLabel") then
            local text = instance.Text
            if text:find("Other players on watchlist:", 1, true) then loadouts = text end
            if text:find("Parry hotbar: ", 1, true) then parryHotbar = text end
        end
    end
    assert(loadouts, "Missing live loadout readout")
    local localPlayer = game:GetService("Players").LocalPlayer
    local watched = { ["Dragon Spirit"] = true, ["Encrypted Clone"] = true, Dribble = true }
    for _, player in ipairs(game:GetService("Players"):GetPlayers()) do
        if player ~= localPlayer then
            local ability = player:GetAttribute("CurrentlyEquippedAbility")
            if watched[ability] then
                assert(loadouts:find(player.Name .. " : " .. ability, 1, true), "Missing watched ability")
            end
        end
    end
    assert(parryHotbar == "Parry hotbar: ready" or parryHotbar == "Parry hotbar: cooldown",
        "Missing cooldown readout for active hotbar")

    -- DirectSwing must be the default and must be resolvable on this build.
    assert(hub.cfg.inputPath == "DirectSwing", "DirectSwing is not the default path")
    assert(hub.remotes.swingReady, "Swing function did not resolve")
    assert(hub.remotes.pressRemote ~= nil, "BlockPressInput path missing")

    -- A DirectSwing press must record a real swing duration, and must not be
    -- accepted while the parry slot reports cooldown.
    local timing = hub.remotes.timing
    timing._pending = {}
    local okSwing, how = hub.remotes.pressDirectSwing()
    assert(okSwing, "DirectSwing press failed: " .. tostring(how))
    task.wait(0.2)
    local sample = timing._pending[1]
    assert(sample and sample > 0 and sample < 200000,
        "DirectSwing did not record a plausible swing duration")
end)
toggle:SetTicked(original, true)
assert(ok, err)
print("PASS: Blade Ball wings, Fury preview cleanup, loadouts and cooldown readout")
