-- Run: luau tests/avatar.luau
local build = require("../ui/avatar")
local R6, R15 = { Name = "R6" }, { Name = "R15" }
local function node(class, parent)
    local obj = { Parent = parent, Transparency = 0.2, Name = class, children = {} }
    function obj:IsA(name) return name == class end
    function obj:Destroy() self.Parent = nil end
    function obj:Clone() return node(class) end
    function obj:GetChildren() return self.children end
    function obj:GetDescendants() return self.children end
    function obj:FindFirstChild(name) return self[name] end
    function obj:FindFirstChildOfClass(name) return self[name] end
    if class == "Accoutrement" then obj.Handle = node("BasePart", obj) end
    if parent then table.insert(parent.children, obj) end
    return obj
end
local function rig(kind)
    local model = node("Model", node("Workspace"))
    model.Head = node("BasePart", model)
    model.Head.Name, model.Head.Color, model.Head.Size = "Head", "original", { Y = 1 }
    model.Humanoid = { RigType = kind }
    for _, name in ipairs({ "RightUpperLeg", "RightLowerLeg", "RightFoot" }) do
        model[name] = node("BasePart", model)
        model[name].Name = name
    end
    return model
end
local players = {}
function players:GetUserIdFromNameAsync(name)
    assert(name == "builderman")
    return 156
end
function players:GetHumanoidDescriptionFromUserIdAsync(id)
    assert(id == 156)
    return node("HumanoidDescription")
end
function players:CreateHumanoidModelFromDescriptionAsync(desc, kind)
    local model = rig(kind)
    model.Head.Color = "copied"
    if desc.RightLeg then
        assert(desc.RightLeg == 139607718)
        node("CharacterMesh", model).BodyPart = "RightLeg"
    else
        node("Accoutrement", model)
    end
    return model
end
local game = {}
function game:GetService() return players end
function game:GetObjects(id)
    assert(id == "rbxassetid://21070012")
    return { node("Accoutrement") }
end
setfenv(build, setmetatable({
    game = game, Instance = { new = node }, CFrame = { new = function() return {} end },
    Enum = { HumanoidRigType = { R6 = R6 }, BodyPart = { RightLeg = "RightLeg" } },
}, { __index = getfenv() }))
local state, current = { cfg = {} }, rig(R6)
local original = node("Accoutrement", current)
local avatar = build(state, function() return current end)
assert(avatar.applyHeadless(true))
assert(avatar.applyKorblox(true))
assert(current.Head.Transparency == 1)
assert(not avatar.equipAssetId("-123"))
assert(not avatar.equipAssetId("https://www.roblox.com/catalog/123abc"))
assert(avatar.equipAssetId("https://www.roblox.com/catalog/21070012/Dominus"))
assert(not avatar.equipAssetId(21070012))
assert(avatar.morphToUser(" @builderman "))
assert(not original.Parent and #state.addedAccs == 1)
assert(avatar.clearAddedAccessories() == 1 and current.Head.Color == "copied")
assert(not avatar.morphToUser("missing"))
assert(avatar.restoreAvatar() and original.Parent == current)
assert(avatar.morphToUser("156"))
local old = current
current = rig(R15)
assert(avatar.refresh())
assert(old.Head.Transparency == 0.2 and original.Parent == old)
assert(current.Head.Color == "copied" and current.RightFoot.Transparency == 1)
avatar.unload()
assert(current.Head.Color == "original" and current.Head.Transparency == 0.2 and current.RightFoot.Transparency == 0.2)
