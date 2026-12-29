-- There is one endless wall instead of workspaces, blocks take their place.
-- Order: programs, input, monitors, appearance, shell, windows, layouts, what the keys do, keys
local brightness = require("brightness")
local colors = require("colors")
local utils = require("utils")
local wallpaper = require("wallpaper")

local home = utils.home
local quickshell = home .. "/.config/quickshell"
local term = "ghostty +new-window"
local dialog = "ghostty --class=ghostty.dialog"
local spotlight = quickshell .. "/spotlight/spotlight.sh"
local lock = quickshell .. "/lock.sh"

local hostname = utils.read_line("/proc/sys/kernel/hostname")
local on_l14 = hostname == "ThinkpadL14"
local on_p53 = hostname == "ThinkpadP53"

-- Input
wm = {
	enable_xwayland = true,
	encourage_csd = false,
	xkb_layout = "us",
	xkb_variant = "altgr-intl",
	repeat_delay = 100,
	repeat_rate = 50,
	xcursor_theme = "Adwaita",
	xcursor_size = 30,
	mouse = { accel_profile = "flat", accel_speed = 0, natural_scroll = false },
	touchpad = {
		accel_profile = "flat",
		accel_speed = 0.5,
		tap_to_click = true,
		natural_scroll = false,
		disable_while_typing = true,
		middle_emulation = true,
	},
	hide_cursor_while_typing = true,
	focus_follows_mouse = true,
}

-- Monitors
local ktc = "Shenzhen KTC Technology Group H32S17 0x00000001"

local function is_docked()
	return utils.find(newm.outputs(), function(output)
		return output.description == ktc
	end) ~= nil
end

-- The panel of the laptop is off while the KTC is there
local function outputs_for(docked)
	return {
		{ name = "eDP-1", enabled = not docked },
		{
			name = "Lenovo Group Limited 0x40A9 Unknown",
			enabled = not docked,
			mode = "1920x1080@60Hz",
			scale = 1,
			pos_x = 0,
			pos_y = 0,
		},
		{
			name = ktc,
			mode = "2560x1440@165Hz",
			scale = 1,
			pos_x = on_l14 and 1920 or 0,
			pos_y = 0,
			adaptive_sync = true,
		},
		{
			name = "Samsung Electric Company S27E360 0x304E4135",
			mode = "1920x1080@60Hz",
			scale = 1,
			pos_x = 1920,
			pos_y = 0,
		},
		{
			name = "ViewSonic Corporation VA1912wSERIES PW6061112038",
			mode = "1440x900@59.89Hz",
			scale = 1,
			pos_x = 3840,
			pos_y = 0,
		},
	}
end

local docked = is_docked()
outputs = outputs_for(docked)

-- Closing the lid does not suspend while docked. Ends with newm
local keep_awake = "tail --pid=" .. utils.read_line("/proc/self/stat"):match("%d+") .. " -f /dev/null"

newm.on("outputs", function()
	if is_docked() ~= docked then
		docked = not docked
		newm.set({ outputs = outputs_for(docked) })
		if docked then
			newm.spawn("systemd-inhibit --what=handle-lid-switch --who=newm --why='KTC connected' " .. keep_awake)
		else
			newm.spawn("pkill -f '^" .. keep_awake .. "'")
		end
	end
	brightness.restore()
end)

if on_l14 then
	newm.on("lid", function(closed)
		if closed then
			newm.spawn(lock)
		end
	end)
end

-- Appearance
local font = "SFProText Nerd Font Propo"
background = { path = wallpaper.path, depth = 1, transition = "grow" }
corner_radius = 0
anim_time = 0.5
anim_curve = "jelly"
anim_squash = 0.06
view = {
	padding = 6,
	corner_radius = 15,
	ssd = { enabled = false },
	shadow = { enabled = true, size = 14, offset = { 0, 4 }, color = "#00000090" },
}
local border = { colors.focused .. "ff", colors.second .. "ff" }
local root_border = { "#ff2d2dff", "#ff8a00ff" }
local function border_colors(pair)
	return { color = pair[1], gradient = { primary = pair[1], secondary = pair[2] } }
end
focus = border_colors(border)
focus.width = 8
focus.distance = 3
focus.gradient.angle = 45
focus.gradient.loop = true
focus.gradient.loop_time = 6
blocks = {
	font = font,
	font_size = 22,
	-- Bright in either theme, what is behind the windows is always dark
	colors = { "#4aa8ff", "#5fd068", "#ffb02e", "#ff6b6b", "#c58bff", "#2fd3c0" },
}
jump = { keys = "asdfqwer", font = font, font_size = 100, color = colors.focused .. "00" }

-- Shell: quickshell
panels = {
	lock = { action = lock },
	launcher = { action = spotlight },
}
enable_unlock_command = false

-- Screens turn off 5 min after locking. Never on the P53: Sunshine's KMS capture finds no monitor while they are off
local screens_off = false
local function power_screens(state)
	for _, output in ipairs(newm.outputs()) do
		newm.spawn(("newmctl -q output %s power %s"):format(output.name, state))
	end
end

local function on_idle(event)
	if event == "idle-lock" and not on_p53 then
		screens_off = true
		newm.after(300, function()
			if screens_off then
				power_screens("off")
			end
		end)
	elseif event == "active" and screens_off then
		screens_off = false
		power_screens("on")
	end
end
energy = {
	idle_times = { math.huge, 600, 1800 }, -- Never dim, lock, suspend
	suspend_command = "grep -q 0 /sys/class/power_supply/AC/online && systemctl suspend",
	idle_callback = on_idle,
}

-- Neither dim, lock nor suspend with something fullscreen, or with caffeine
local caffeine = false
local function update_idle()
	local fullscreen = utils.find(newm.workspaces(), function(workspace)
		return workspace.fullscreen
	end)
	newm.inhibit_idle(caffeine or fullscreen ~= nil)
end
newm.on("fullscreen", update_idle)

local function toggle_caffeine()
	caffeine = not caffeine
	update_idle()
	utils.notify("-t", "2000", "Caffeine " .. (caffeine and "on" or "off"))
end

on_startup = function()
	newm.spawn("dbus-update-activation-environment --systemd --all && systemctl --user start sway-session.target")
	newm.spawn("wl-paste --type text --watch cliphist store")
	newm.spawn("wl-paste --type image --watch cliphist store")
	wallpaper.start()
	newm.spawn(spotlight .. " start")
	newm.spawn("quickshell -n -d -p " .. quickshell .. "/lock.qml")
	newm.spawn("rfkill block bluetooth")
	if on_p53 then
		newm.spawn("systemctl --user start podman.socket")
		newm.spawn(home .. "/Git/selfhost/instances.sh")
	end
end

-- Windows
scratchpad = { minimize = true }

local floating = {
	["ghostty.dialog"] = { 0.8, 0.8 },
	imv = { 0.8, 0.8 },
	download = { 0.8, 0.8 },
	["xdg-desktop-portal-gtk"] = { 0.6, 0.6 },
	pinentry = { 0.6, 0.2 },
	Pinentry = { 0.6, 0.2 },
	filechooser = {},
}
local floating_titles =
	{ "Open File", "Save File", "Choose Files", "Save As", "Confirm to replace files", "File Operation Progress" }

-- Pictures and videos keep their colors, and are displayed directly in fullscreen
local opaque = { "mpv", "imv", "zen", "firefox", "chrom", "brave", "moonlight", "swappy", "satty" }

local function placement(window)
	local title = window.title or ""
	if title:lower():find("^picture[-%s]?in[-%s]?picture") then
		return { float = true, float_size = { 0.25, 0.25 }, float_pos = { 0.86, 0.86 } }
	end
	local size = floating[window.app_id]
	if size then
		return { float = true, float_size = size[1] and size, float_pos = { 0.5, 0.5 } }
	end
	return { float = utils.has_any(title, floating_titles) or nil }
end

view.rules = function(window)
	local rules = placement(window)
	if window.role ~= "layer" and not utils.has_any((window.app_id or ""):lower(), opaque) then
		rules.opacity = 0.88
		rules.blur = { radius = 5, passes = 3 }
	end
	return rules
end

-- By program, those in a terminal by the title it is started with
local marks = { firefox = "b", zen = "b", chromium = "b", nvim = "e", yazi = "f", btop = "s" }
local sharing = {
	"^Firefox .+ Sharing Indicator$",
	"^Firefox .+ Indicador de compartición$",
	"is sharing your screen",
	"is sharing a window",
}

newm.on("window_open", function(window)
	for name, mark in pairs(marks) do
		if window.app_id:find(name, 1, true) or window.title == name then
			newm.mark(mark, window)
		end
	end
	local is_sharing = utils.find(sharing, function(pattern)
		return window.title:find(pattern)
	end)
	if is_sharing then
		newm.move_to_scratchpad(window)
	end
end)

-- Layouts, applied again whenever a window comes or goes. Not if there are blocks, or once windows are moved or resized by hand
local layout = utils.grid(2)
local places = {}

local function arrange(windows)
	windows = windows or newm.views(newm.get_active_workspace())
	local has_blocks = utils.find(windows, function(window)
		return window.block
	end)
	local tiled = utils.filter(windows, function(window)
		return window.tiled
	end)
	if not layout or has_blocks or #tiled == 0 then
		return
	end
	table.sort(tiled, utils.is_before)
	layout(tiled)
	newm.arrange(tiled)
	places = {}
	for _, window in ipairs(tiled) do
		places[window.id] = utils.place(window)
	end
end

local function arrange_untouched()
	local windows = newm.views(newm.get_active_workspace())
	local touched = utils.find(windows, function(window)
		return window.tiled and places[window.id] and places[window.id] ~= utils.place(window)
	end)
	if not touched then
		arrange(windows)
	end
end

newm.on("window_open", arrange_untouched)
newm.on("window_close", arrange_untouched)

local function set_layout(new)
	layout = new
	arrange()
end

local function set_grid(rows)
	set_layout(utils.grid(rows))
end

-- Windows wanting attention get it
newm.on("window_urgent", newm.focus_view)

if on_l14 then
	newm.on("window_open", function(window)
		if window.app_id == "com.moonlight_stream.Moonlight" and window.title == "ThinkpadP53 - Moonlight" then
			newm.toggle_fullscreen(true)
		end
	end)
end

-- The border of a terminal is red while it runs something as root, or has a shell of root
local root_commands = { sudo = true, doas = true, su = true, run0 = true, pkexec = true }
local current_border = border

-- Titles are those of nushell, "folder> program", and of the bash of root, "root@host:folder"
local function is_root(window)
	return window.app_id:find("ghostty", 1, true)
		and (window.title:find("^root@") or root_commands[window.title:match("> (%S+)$")])
end

local function update_border(window)
	local wanted = is_root(window) and root_border or border
	if window.focused and wanted ~= current_border then
		current_border = wanted
		newm.set({ focus = border_colors(wanted) })
	end
end
newm.on("window_focus", update_border)
newm.on("window_title", update_border)

on_reconfigure = function()
	update_idle()
	local focused = newm.find_focused_view()
	if focused then
		update_border(focused)
	end
end

-- Projects: Super+a and the letter opens one in a block of its own, or goes to it
local projects = {
	n = { name = "newm", path = home .. "/Git/newm", url = "https://github.com/CRAG666/newm-next-lua" },
	d = { name = "dotfiles", path = home .. "/Git/dotfiles", url = "https://github.com/CRAG666/dotfiles" },
}

-- Blocks change once the animation before is over
local settle_time = anim_time + 0.1

local function open_project(project)
	local open = utils.find(newm.views(), function(window)
		return window.block_name == project.name
	end)
	if open then
		return newm.focus_view(open)
	end
	local terminal = term .. " --working-directory=" .. utils.quote(project.path)
	local editor = utils.open_window(("%s --title=nvim -e %s/.local/share/bob/nvim-bin/nvim ."):format(terminal, home))
	if not editor then
		return utils.notify("No window for " .. project.name)
	end
	newm.focus_view(editor)
	newm.sleep(settle_time)
	newm.group_focused_view()
	newm.sleep(settle_time)
	newm.name_block(project.name)
	-- Windows opened from within a block belong to it
	utils.open_window(terminal)
	utils.open_window("zen-browser --new-window " .. utils.quote(project.url))
	newm.focus_view(editor)
end

-- What the keys do

-- Only blocks with a name have a title. Until there is a better one (newmctl name-block) it is the program
local function name_new_block()
	local focused = newm.find_focused_view()
	if focused and focused.block and not focused.block_name then
		newm.name_block(focused.app_id:match("[^.]+$"))
	end
end

local function change_block(action, ...)
	action(...)
	newm.after(settle_time, name_new_block)
end

local function rename_block()
	local focused = newm.find_focused_view()
	if focused and focused.block then
		newm.spawn(spotlight .. " block-name")
	else
		utils.notify("-t", "2000", "Not in a block", "Super+g makes one")
	end
end

-- The window used in block n, or its first one. Once more goes back to the block before
local block, block_before
newm.on("window_focus", function(window)
	if window.block and window.block ~= block then
		block, block_before = window.block, block
	end
end)

local function go_to_block(n)
	local focused = newm.find_focused_view()
	if focused and focused.block == n then
		n = block_before
	end
	local window = utils.find(newm.views(), function(window)
		return window.block == n
	end)
	if window then
		newm.focus_view(window)
	end
end

-- Jump to a window by typing its label
local function jump_to(matches)
	newm.jump(utils.filter(newm.views(), matches))
end

local function jump_to_program(name)
	jump_to(function(window)
		return window.app_id == name
	end)
end

local function jump_in_block()
	local focused = newm.find_focused_view()
	jump_to(function(window)
		return focused and window.block == focused.block
	end)
end

-- The first window of each
local function jump_to_block()
	local seen = {}
	jump_to(function(window)
		local first = window.block and not seen[window.block]
		if first then
			seen[window.block] = true
		end
		return first
	end)
end

local function toggle_mark()
	local focused = newm.find_focused_view()
	if focused and focused.marks[1] then
		newm.unmark(focused.marks[1])
	else
		newm.spawn(spotlight .. " mark-add")
	end
end

local function screenshot_output()
	local workspace = newm.get_active_workspace()
	local output = utils.find(newm.outputs(), function(output)
		return output.workspace == workspace
	end)
	if output then
		newm.spawn(("newmctl screenshot - output:%s | swappy -f -"):format(output.name))
	end
end

-- Keys: L is Super, C Ctrl, A Alt, S or a capital letter Shift. "L-y m" is Super+y, then m
key_bindings = {}
local function bind(...)
	table.insert(key_bindings, { ... })
end
local function run(keys, command)
	bind(keys, newm.spawn, command)
end

-- Directions, from afar they are about blocks: Focus, change places, merge
for key, direction in pairs({ h = { -1, 0 }, j = { 0, 1 }, k = { 0, -1 }, l = { 1, 0 } }) do
	bind("L-" .. key, newm.move, table.unpack(direction))
	bind("L-S-" .. key, newm.move_focused_view, table.unpack(direction))
	bind("L-C-" .. key, change_block, newm.resize_focused_view, table.unpack(direction))
end
for key, direction in pairs({ u = { -1, -1 }, i = { 1, -1 }, n = { -1, 1 }, m = { 1, 1 } }) do
	bind("L-" .. key, newm.move, table.unpack(direction))
end

-- Outputs: go to it, take the window along
bind("L-A-h", newm.move_workspace, -1)
bind("L-A-l", newm.move_workspace, 1)
bind("L-A-j", newm.change_focused_view_workspace, -1)
bind("L-A-k", newm.change_focused_view_workspace, 1)

-- View
bind("L-", newm.toggle_overview) -- Super on its own
bind("L-comma", newm.basic_scale, 1)
bind("L-period", newm.basic_scale, -1)
bind("L-Tab", newm.move_next_view, 1)
bind("L-t", newm.move_in_stack, 1)

-- Window
bind("L-q", newm.close_focused_view)
bind("L-f", newm.toggle_fullscreen)
bind("L-F", newm.toggle_focused_view_floating)
bind("L-p", newm.pin_focused_view, "left")
bind("L-P", newm.pin_focused_view, "right")
bind("L-s", newm.toggle_scratchpad)
bind("L-S", newm.move_to_scratchpad)
bind("L-M", toggle_mark)

-- Blocks
for n = 1, 10 do
	bind("L-" .. n % 10, go_to_block, n)
end
bind("L-w", newm.go_to_next_block, -1)
bind("L-e", newm.go_to_next_block, 1)
bind("L-g", change_block, newm.group_focused_view)
bind("L-G", newm.dissolve_focused_block)
bind("L-r", rename_block)
for key, project in pairs(projects) do
	bind("L-a " .. key, open_project, project)
end

-- Layouts
for rows = 2, 5 do
	bind("L-y " .. rows, set_grid, rows)
end
bind("L-y m", set_layout, utils.main)
bind("L-y o", set_layout)
bind("L-y r", arrange)

-- Jump
bind("L-semicolon j", newm.jump)
bind("L-semicolon semicolon", newm.jump, "tiled")
bind("L-semicolon S-semicolon", newm.jump, "tiled", false)
bind("L-semicolon a", newm.jump, "all", false)
bind("L-semicolon A", newm.jump, "all")
bind("L-semicolon f", newm.jump, "floating", false)
bind("L-semicolon F", newm.jump, "floating")
bind("L-semicolon s", newm.jump, "scratchpad")
bind("L-semicolon t", jump_to_program, "com.mitchellh.ghostty")
bind("L-semicolon z", jump_to_program, "zen")
bind("L-semicolon c", jump_in_block)
bind("L-semicolon w", jump_to_block)

-- Programs
run("L-Return", term)
run("XF86Mail", term .. " --title=aerc -e aerc")
run("XF86Search", os.getenv("BROWSER") or "xdg-open about:blank")
run("L-space", spotlight)
for keys, mode in pairs({
	["L-BackSpace"] = "commands",
	["L-v"] = "clipboard",
	XF86Launch6 = "clipboard",
	XF86Launch7 = "run",
	XF86Open = "launcher",
	Find = "windows",
	["L-apostrophe"] = "marks",
	XF86Tools = "tools",
	XF86Favorites = "bookmarks",
	["L-b"] = "quicklinks",
	["L-U"] = "selection",
	XF86Launch8 = "wifi",
	XF86Launch9 = "bluetooth",
	["L-c"] = "passwords",
	["L-A-n"] = "notes",
	["L-A-w"] = "wallpapers",
}) do
	run(keys, spotlight .. " " .. mode)
end
for keys, program in pairs({ XF86Launch5 = "wiremix", XF86AudioPreset = "wiremix", F19 = "btop", XF86Explorer = "yazi" }) do
	run(keys, ("%s --title=%s -e %s"):format(dialog, program, program))
end

-- System
run("L-Escape", lock)
bind("L-A-r", newm.update_config)
bind("L-C", toggle_caffeine)

-- Multimedia, also while locked
local volume = "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ %s && pw-play " .. quickshell .. "/osd/vol.wav"
run("XF86AudioRaiseVolume", volume:format("5%+"))
run("XF86AudioLowerVolume", volume:format("5%-"))
run("XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
run("XF86AudioMicMute", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle")
run("XF86AudioPrev", "playerctl previous")
run("XF86AudioNext", "playerctl next")
run("XF86AudioPlay", "playerctl --all-players play-pause")
bind("XF86MonBrightnessUp", brightness.change, 1)
bind("XF86MonBrightnessDown", brightness.change, -1)

-- Screenshots: region, full, output, window
run("Print s", [[grim -g "$(slurp -d)" - | swappy -f -]])
run("Print f", "grim - | swappy -f -")
run("Print w", "newmctl screenshot - active | swappy -f -")
bind("Print o", screenshot_output)
