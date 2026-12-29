-- One level for all screens: the panel with brightnessctl, monitors with DDC
local newm = require("newm")
local utils = require("utils")

local STEPS = 16
local LAST_BUS = 63
local runtime = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local state = (os.getenv("XDG_STATE_HOME") or utils.home .. "/.local/state") .. "/brightness"

local level = tonumber(utils.read_line(state)) or 50
local applied, applying, buses

local function ddc(bus, multiplier, command)
	local _, status = newm.exec(
		("timeout 3 ddcutil --bus %d --skip-ddc-checks --noverify --sleep-multiplier %s %s 2>&1"):format(
			bus,
			multiplier,
			command
		)
	)
	return status == 0
end

-- Only those of a graphics card: others are the touchpad or sensors
local function find_buses()
	local found = {}
	for bus = 0, LAST_BUS do
		local parent = ("/sys/class/i2c-dev/i2c-%d/device/../"):format(bus)
		if (utils.exists(parent .. "drm") or utils.exists(parent .. "edid")) and ddc(bus, ".05", "getvcp 10") then
			table.insert(found, bus)
		end
	end
	return found
end

-- The level possibly changes meanwhile, a monitor takes a while
local function apply()
	if applying then
		return
	end
	applying = true
	while applied ~= level do
		local target = level
		local found = buses or find_buses()
		buses = found
		newm.exec(("brightnessctl -q s %d%%"):format(target))
		local answered = #found == 0
		for _, bus in ipairs(found) do
			answered = ddc(bus, ".1", "setvcp 10 " .. target) or answered
		end
		applied = target
		if not answered then
			buses = nil
		end
	end
	applying = false
end

-- Quickshell is the one reading the fifo, without it this would wait forever
local function show()
	local pid = utils.read_line(runtime .. "/osd.fifo.pid")
	if pid and utils.read_line("/proc/" .. pid .. "/comm") == "quickshell" then
		utils.write(runtime .. "/osd.fifo", "brightness ", level, "\n")
	end
end

local brightness = {}

function brightness.set(percent)
	level = math.max(0, math.min(100, percent))
	utils.write(state, level, "\n")
	show()
	apply()
end

-- To the next of 16 steps
function brightness.change(delta)
	local step = delta > 0 and (level * STEPS + 8) // 100 or -((8 - level * STEPS) // 100)
	step = math.max(0, math.min(STEPS, step + delta))
	brightness.set((step * 100 + 8) // STEPS)
end

-- Monitors do not answer right after they have been plugged in
function brightness.restore()
	for _ = 1, 6 do
		applied, buses = nil, nil
		apply()
		local external = utils.find(newm.outputs(), function(output)
			return not output.name:find("^eDP")
		end)
		if not external or buses and #buses > 0 then
			return
		end
		newm.sleep(5)
	end
end

return brightness
