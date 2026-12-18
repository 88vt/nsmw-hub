-- Blank GUI preview for tests/gui/library.luau.
local Library = getgenv and getgenv().nsmwTestUiLib
if not Library and readfile and isfile and isfile("tests/gui/library.luau") then
    local fn, err = loadstring(readfile("tests/gui/library.luau"))
    assert(fn, "Failed to load tests/gui/library.luau: " .. tostring(err))
    Library = fn()
end
assert(Library, "Run tests/gui/library.luau first.")

local ui = Library.new({
    title = "NSMW",
    short_title = "NS",
    footer = "NSMW Hub • GUI Testing",
    config_path = "NSMW_UI/preview_config.json",
})

local mainTab = ui:create_tab("Main", "file:combat", "General")
local settingsTab = ui:create_tab("Settings", "file:config", "Misc")

local overview = mainTab:create_group("Overview", "left")
overview:create_label("Preview_Info", { title = "NSMW GUI Template", text = "Press RightShift or [-] to minimize into the floating pill." })

local theme = settingsTab:create_group("UI Settings", "left")
theme:create_dropdown("Preview_Accent", { title = "Accent Color", options = ui:accent_names(), default = "White", callback = function(v) ui:set_accent(v) end })
theme:create_dropdown("Preview_Bg", { title = "Background", options = ui:background_names(), default = "Black", callback = function(v) ui:set_background(v) end })
theme:create_slider("Preview_Scale", { title = "UI Scale", minimum = 65, maximum = 140, default = 100, rounding = true, suffix = "%", callback = function(v) ui:set_ui_scale(v) end })
theme:create_slider("Preview_Alpha", { title = "Transparency", minimum = 0, maximum = 50, default = 0, rounding = true, suffix = "%", callback = function(v) ui:set_panel_alpha(v) end })
theme:create_toggle("Preview_Glow", { title = "Ambient Glow", default = true, callback = function(v) ui:set_glow(v) end })
theme:create_button(nil, { title = "Reset Position", button_text = "Reset", callback = function() ui:reset_position() end })
theme:create_button(nil, { title = "Unload UI", button_text = "Unload", callback = function() ui:unload() end })

ui:notify({ title = "NSMW", text = "GUI preview loaded", duration = 2.5 })
return ui
