-- WezTerm: font, colors and panes. The shortcuts use Cmd on a Mac, where Ctrl+arrows switch desktops
-- and Ctrl+D ends a program, and Ctrl on Linux.
local wezterm = require 'wezterm'
local act = wezterm.action
local config = wezterm.config_builder()

config.font = wezterm.font 'JetBrainsMono Nerd Font'
config.font_size = 13.0
config.color_scheme = 'Catppuccin Mocha'
config.colors = { foreground = '#D4D4D4', background = '#1F1F1F' }
config.hide_tab_bar_if_only_one_tab = true

local mac = wezterm.target_triple:find 'darwin' ~= nil
local main = mac and 'CMD' or 'CTRL'
local move = mac and 'CMD|OPT' or 'CTRL'

config.keys = {
  { key = 't', mods = main, action = act.SpawnTab 'CurrentPaneDomain' },
  -- A new pane on the right, or with Shift, below
  { key = 'd', mods = main, action = act.SplitHorizontal { domain = 'CurrentPaneDomain' } },
  { key = 'd', mods = main .. '|SHIFT', action = act.SplitVertical { domain = 'CurrentPaneDomain' } },
  -- Close the pane, not the whole tab
  { key = 'w', mods = mac and 'CMD' or 'CTRL|SHIFT', action = act.CloseCurrentPane { confirm = true } },
}
for _, direction in ipairs { 'Left', 'Right', 'Up', 'Down' } do
  table.insert(config.keys, { key = direction .. 'Arrow', mods = move, action = act.ActivatePaneDirection(direction) })
end

return config
