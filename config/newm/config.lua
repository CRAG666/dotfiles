-- There is one endless wall instead of workspaces, blocks take their place.
-- Order: programs, input, monitors, appearance, shell, windows, layouts, what the keys do, keys
local brightness = require("brightness")
local colors = require("colors")
local wallpaper = require("wallpaper")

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
focus = {
	width = 8,
	distance = 3,
	color = border[1],
	gradient = {
		primary = border[1],
		secondary = border[2],
		angle = 45,
		loop = true,
		loop_time = 6,
	},
}
blocks = {
	font = "SFProText Nerd Font Propo",
	font_size = 22,
	-- Bright in either theme, what is behind the windows is always dark
	colors = { "#4aa8ff", "#5fd068", "#ffb02e", "#ff6b6b", "#c58bff", "#2fd3c0" },
}
jump = { keys = "asdfqwer", font = "SFProText Nerd Font Propo", font_size = 100, color = colors.focused .. "00" }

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
	if event == "idle-lock" and hostname ~= "ThinkpadP53" then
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
	local fullscreen = false
	for _, workspace in ipairs(newm.workspaces()) do
		fullscreen = fullscreen or workspace.fullscreen
	end
	newm.inhibit_idle(caffeine or fullscreen)
end
newm.on("fullscreen", update_idle)

local function toggle_caffeine()
	caffeine = not caffeine
	update_idle()
	newm.spawn(("notify-send -t 2000 'Caffeine %s'"):format(caffeine and "on" or "off"))
end

on_startup = function()
	newm.spawn("dbus-update-activation-environment --systemd --all && systemctl --user start sway-session.target")
	newm.spawn("wl-paste --type text --watch cliphist store")
	newm.spawn("wl-paste --type image --watch cliphist store")
	wallpaper.start()
	newm.spawn(spotlight .. " start")
	newm.spawn("quickshell -n -d -p " .. home .. "/.config/quickshell/lock.qml")
	newm.spawn("rfkill block bluetooth")
	if hostname == "ThinkpadP53" then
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

local function is_opaque(window)
	local app_id = (window.app_id or ""):lower()
	for _, name in ipairs(opaque) do
		if app_id:find(name, 1, true) then
			return true
		end
	end
	return false
end

local function placement(window)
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
	return {}
end

view.rules = function(window)
	local rules = placement(window)
	if window.role ~= "layer" and not is_opaque(window) then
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
	for _, title in ipairs(sharing) do
		if window.title:find(title) then
			return newm.move_to_scratchpad(window)
		end
	end
end)

-- Layouts, applied again whenever a window comes or goes. Not if there are blocks, or once windows are moved or resized by hand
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
local places = {}

local function place(window)
	return ("%g %g %g %g"):format(window.i, window.j, window.w, window.h)
end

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
		places = {}
		for _, window in ipairs(windows) do
			places[window.id] = place(window)
		end
	end
end

local function arrange_untouched()
	for _, window in ipairs(newm.views(newm.get_active_workspace())) do
		if window.tiled and places[window.id] and places[window.id] ~= place(window) then
			return
		end
	end
	arrange()
end

newm.on("window_open", arrange_untouched)
newm.on("window_close", arrange_untouched)

local function set_layout(new)
	layout = new
	arrange()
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
		newm.set({ focus = { color = wanted[1], gradient = { primary = wanted[1], secondary = wanted[2] } } })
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

local function open_window(command)
	local known = {}
	for _, window in ipairs(newm.views()) do
		known[window.id] = true
	end
	newm.spawn(command)
	for _ = 1, 100 do
		newm.sleep(0.1)
		for _, window in ipairs(newm.views()) do
			if not known[window.id] then
				return window
			end
		end
	end
end

local function open_project(project)
	for _, window in ipairs(newm.views()) do
		if window.block_name == project.name then
			return newm.focus_view(window)
		end
	end
	local terminal = ("%s --working-directory='%s'"):format(term, project.path)
	local editor = open_window(("%s --title=nvim -e %s/.local/share/bob/nvim-bin/nvim ."):format(terminal, home))
	if not editor then
		return newm.spawn(("notify-send 'No window for %s'"):format(project.name))
	end
	newm.focus_view(editor)
	newm.sleep(anim_time + 0.1)
	newm.group_focused_view()
	newm.sleep(anim_time + 0.1)
	newm.name_block(project.name)
	-- Windows opened from within a block belong to it
	open_window(terminal)
	open_window(("zen-browser --new-window '%s'"):format(project.url))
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

-- Blocks change once the animation before is over
local function change_block(action, ...)
	action(...)
	newm.after(anim_time + 0.1, name_new_block)
end

local function rename_block()
	local focused = newm.find_focused_view()
	if focused and focused.block then
		newm.spawn(spotlight .. " block-name")
	else
		newm.spawn("notify-send -t 2000 'Not in a block' 'Super+g makes one'")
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
	for _, window in ipairs(newm.views()) do
		if window.block == n then
			return newm.focus_view(window)
		end
	end
end

-- Jump to a window by typing its label
local function jump_to(matches)
	local focused, windows = newm.find_focused_view(), {}
	for _, window in ipairs(newm.views()) do
		if matches(window, focused) then
			table.insert(windows, window)
		end
	end
	newm.jump(windows)
end

local function from_program(name)
	return function(window)
		return window.app_id == name
	end
end

local function first_of_each_block()
	local seen = {}
	return function(window)
		local first = window.block and not seen[window.block]
		if first then
			seen[window.block] = true
		end
		return first
	end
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
	for _, output in ipairs(newm.outputs()) do
		if output.workspace == newm.get_active_workspace() then
			return newm.spawn(("newmctl screenshot - output:%s | swappy -f -"):format(output.name))
		end
	end
end

-- Keys: L is Super, C Ctrl, A Alt, S or a capital letter Shift. "L-y m" is Super+y, then m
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
	bind("L-y " .. rows, set_layout, grid(rows))
end
bind("L-y m", set_layout, main)
bind("L-y o", set_layout, nil)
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
bind("L-semicolon t", jump_to, from_program("com.mitchellh.ghostty"))
bind("L-semicolon z", jump_to, from_program("zen"))
bind("L-semicolon c", jump_to, function(window, focused)
	return focused and window.block == focused.block
end)
bind("L-semicolon w", function()
	jump_to(first_of_each_block())
end)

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

-- Screenshots: region, full, output, window
run("Print s", [[grim -g "$(slurp -d)" - | swappy -f -]])
run("Print f", "grim - | swappy -f -")
run("Print w", "newmctl screenshot - active | swappy -f -")
bind("Print o", screenshot_output)
