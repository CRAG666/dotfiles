-- There is one endless wall instead of workspaces, blocks take their place. A mode is a sequence: Super+f, then f.
local brightness = require("brightness")
local colors = require("colors")

local home = os.getenv("HOME")
local term = "ghostty +new-window"
local dialog = "ghostty --class=ghostty.dialog"
local spotlight = home .. "/.config/quickshell/spotlight/spotlight.sh"
local lock = home .. "/.config/quickshell/lock.sh"

local function first_line(path)
	local file = assert(io.open(path))
	local line = file:read("l")
	file:close()
	return line
end

local hostname = first_line("/proc/sys/kernel/hostname")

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
local on_l14 = hostname == "ThinkpadL14"

local function is_docked()
	for _, output in ipairs(newm.outputs()) do
		if output.description == ktc then
			return true
		end
	end
	return false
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
local keep_awake = "tail --pid=" .. first_line("/proc/self/stat"):match("%d+") .. " -f /dev/null"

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
background = { path = false } -- awww, started below
corner_radius = 0
anim_time = 0.25
view = {
	padding = 6,
	corner_radius = 15,
	ssd = { enabled = false },
	shadow = { enabled = true, size = 14, offset = { 0, 4 }, color = "#00000090" },
}
focus = {
	width = 3,
	distance = 3,
	color = colors.focused .. "ff",
	gradient = { primary = colors.focused .. "ff", secondary = colors.second .. "ff", angle = 45 },
}
blocks = {
	font = "SFProText Nerd Font Propo",
	colors = { colors.focused, colors.selected, colors.urgent, colors.pinned, colors.second, colors.sticky },
}

-- The shell is quickshell, idling is up to swayidle
panels = {
	lock = { action = lock },
	launcher = { action = spotlight },
}
energy = { idle_times = {} }
enable_unlock_command = false

-- Windows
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

view.rules = function(window)
	local title = window.title or ""
	if title:lower():find("^picture[-%s]?in[-%s]?picture") then
		return { float = true, float_size = { 0.25, 0.25 }, float_pos = { 0.86, 0.86 } }
	end
	local size = floating[window.app_id]
	if size then
		return { float = true, float_size = size[1] and size, float_pos = { 0.5, 0.5 } }
	end
	for _, name in ipairs(floating_titles) do
		if title:find(name, 1, true) then
			return { float = true }
		end
	end
end

on_startup = function()
	newm.spawn("dbus-update-activation-environment --systemd --all && systemctl --user start sway-session.target")
	newm.spawn("wl-paste --type text --watch cliphist store")
	newm.spawn("wl-paste --type image --watch cliphist store")
	newm.spawn(home .. "/.config/awww/awwwallpaper.sh")
	newm.spawn(spotlight .. " start")
	newm.spawn("quickshell -n -d -p " .. home .. "/.config/quickshell/lock.qml")
	newm.spawn("swayidle -w")
	newm.spawn("rfkill block bluetooth")
	if hostname == "ThinkpadP53" then
		newm.spawn("systemctl --user start podman.socket")
		newm.spawn(home .. "/Git/selfhost/instances.sh")
	end
end

-- Keys
key_bindings = {}
local function bind(keys, action, ...)
	local arguments = table.pack(...)
	table.insert(key_bindings, {
		keys,
		function()
			action(table.unpack(arguments))
		end,
	})
end
local function run(keys, command)
	bind(keys, newm.spawn, command)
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
	for _, window in ipairs(newm.views()) do
		if window.block == n then
			return newm.focus_view(window)
		end
	end
end

bind("L-q", newm.close_focused_view)
bind("L-A-r", newm.update_config)

for key, direction in pairs({ h = { -1, 0 }, j = { 0, 1 }, k = { 0, -1 }, l = { 1, 0 } }) do
	bind("L-" .. key, newm.move, table.unpack(direction))
	bind("L-S-" .. key, newm.move_focused_view, table.unpack(direction))
	bind("L-A-" .. key, newm.resize_focused_view, table.unpack(direction))
	bind("L-r " .. key, newm.resize_focused_view, table.unpack(direction))
	bind("L-w " .. key, newm.merge_focused_block, table.unpack(direction))
end
for key, direction in pairs({ u = { -1, -1 }, o = { 1, -1 }, m = { -1, 1 }, period = { 1, 1 } }) do
	bind("L-" .. key, newm.move, table.unpack(direction))
end

-- Outputs
bind("L-C-h", newm.move_workspace, -1)
bind("L-C-l", newm.move_workspace, 1)
bind("L-C-j", newm.change_focused_view_workspace, -1)
bind("L-C-k", newm.change_focused_view_workspace, 1)

-- Blocks
for n = 1, 10 do
	bind("L-" .. n % 10, go_to_block, n)
end
bind("L-Left", newm.go_to_next_block, -1)
bind("L-Right", newm.go_to_next_block, 1)
bind("L-z", newm.go_to_next_block, 1)
bind("L-g", newm.group_focused_view)
bind("L-G", newm.dissolve_focused_block)

-- Layouts, applied again whenever a window comes or goes. Not if there are blocks, these are arranged by hand
local function grid(rows)
	return function(windows)
		for n, window in ipairs(windows) do
			window.i, window.j, window.w, window.h = (n - 1) // rows, (n - 1) % rows, 1, 1
		end
	end
end

local function main(windows)
	for n, window in ipairs(windows) do
		window.i, window.j, window.w, window.h = 1, n - 2, 1, 1
	end
	windows[1].i, windows[1].j, windows[1].h = 0, 0, math.max(1, #windows - 1)
end

local layout = grid(2)

local function arrange()
	local windows = {}
	for _, window in ipairs(newm.views(newm.get_active_workspace())) do
		if window.block then
			return
		end
		if window.tiled then
			table.insert(windows, window)
		end
	end
	if layout and #windows > 0 then
		table.sort(windows, function(a, b)
			if a.i ~= b.i then
				return a.i < b.i
			end
			return a.j < b.j or a.j == b.j and a.id < b.id
		end)
		layout(windows)
		newm.arrange(windows)
	end
end

newm.on("window_open", arrange)
newm.on("window_close", arrange)
local function set_layout(new)
	layout = new
	arrange()
end
for rows = 2, 5 do
	bind("L-y " .. rows, set_layout, grid(rows))
end
bind("L-y m", set_layout, main)
bind("L-y o", set_layout, nil)
bind("L-y r", arrange)

-- Windows wanting attention get it
newm.on("window_urgent", newm.focus_view)

if on_l14 then
	newm.on("window_open", function(window)
		if window.app_id == "com.moonlight_stream.Moonlight" and window.title == "ThinkpadP53 - Moonlight" then
			newm.toggle_fullscreen(true)
		end
	end)
end

-- Overview and zoom
bind("L-Tab", newm.toggle_overview)
bind("L-minus", newm.basic_scale, 1)
bind("L-equal", newm.basic_scale, -1)
bind("L-semicolon", newm.move_next_view, 1)
bind("L-t", newm.move_in_stack, 1)

bind("L-f f", newm.toggle_fullscreen)
bind("L-F", newm.toggle_focused_view_floating)

-- Programs
run("L-Escape", lock)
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
	["L-apostrophe"] = "windows",
	XF86Tools = "tools",
	XF86Favorites = "bookmarks",
	["L-b"] = "quicklinks",
	["L-U"] = "selection",
	XF86Launch8 = "wifi",
	XF86Launch9 = "bluetooth",
	["L-c"] = "passwords",
	["L-n"] = "notes",
	["L-A-w"] = "wallpapers",
}) do
	run(keys, spotlight .. " " .. mode)
end
for keys, program in pairs({ XF86Launch5 = "wiremix", XF86AudioPreset = "wiremix", F19 = "btop", XF86Explorer = "yazi" }) do
	run(keys, ("%s --title=%s -e %s"):format(dialog, program, program))
end

-- Multimedia, also while locked
local volume = "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ %s && pw-play " .. home .. "/.config/quickshell/osd/vol.wav"
run("XF86AudioRaiseVolume", volume:format("5%+"))
run("XF86AudioLowerVolume", volume:format("5%-"))
run("XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
run("XF86AudioMicMute", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle")
run("XF86AudioPrev", "playerctl previous")
run("XF86AudioNext", "playerctl next")
run("XF86AudioPlay", "playerctl --all-players play-pause")
bind("XF86MonBrightnessUp", brightness.change, 1)
bind("XF86MonBrightnessDown", brightness.change, -1)

-- Neither dim, lock nor suspend with something fullscreen, or with caffeine
local caffeine = false
local function update_idle()
	local fullscreen = false
	for _, workspace in ipairs(newm.workspaces()) do
		fullscreen = fullscreen or workspace.fullscreen
	end
	newm.inhibit_idle(caffeine or fullscreen)
end
newm.on("fullscreen", update_idle)
on_reconfigure = update_idle

bind("L-C", function()
	caffeine = not caffeine
	update_idle()
	newm.spawn(("notify-send -t 2000 'Caffeine %s'"):format(caffeine and "on" or "off"))
end)

-- Screenshots: region, full, output, window
run("Print s", [[grim -g "$(slurp -d)" - | swappy -f -]])
run("Print f", "grim - | swappy -f -")
run("Print w", "newmctl screenshot - active | swappy -f -")
bind("Print o", function()
	for _, output in ipairs(newm.outputs()) do
		if output.workspace == newm.get_active_workspace() then
			return newm.spawn(("newmctl screenshot - output:%s | swappy -f -"):format(output.name))
		end
	end
end)
