-- What does not depend on this configuration: files, shell, lists, windows
local utils = { home = os.getenv("HOME") }

-- nil if there is no such file
function utils.read_line(path)
	local file = io.open(path)
	if not file then
		return nil
	end
	local line = file:read("l")
	file:close()
	return line
end

function utils.write(path, ...)
	local file = assert(io.open(path, "w"))
	assert(file:write(...))
	file:close()
end

function utils.exists(path)
	local file = io.open(path)
	if file then
		file:close()
	end
	return file ~= nil
end

-- As one word for the shell
function utils.quote(text)
	return "'" .. text:gsub("'", "'\\''") .. "'"
end

-- Takes the arguments of notify-send
function utils.notify(...)
	local words = { "notify-send" }
	for _, word in ipairs({ ... }) do
		table.insert(words, utils.quote(word))
	end
	newm.spawn(table.concat(words, " "))
end

-- The first one which matches
function utils.find(list, matches)
	for _, item in ipairs(list) do
		if matches(item) then
			return item
		end
	end
end

function utils.filter(list, matches)
	local found = {}
	for _, item in ipairs(list) do
		if matches(item) then
			table.insert(found, item)
		end
	end
	return found
end

function utils.has_any(text, words)
	return utils.find(words, function(word)
		return text:find(word, 1, true)
	end) ~= nil
end

-- Runs a program and waits up to 10 s for its window. Told by newm, instead of comparing all windows again and again
local opened
newm.on("window_open", function(window)
	opened = opened or window
end)

function utils.open_window(command)
	opened = nil
	newm.spawn(command)
	for _ = 1, 100 do
		newm.sleep(0.1)
		if opened then
			return opened
		end
	end
end

-- Columns from left to right, each from top to bottom
function utils.is_before(a, b)
	if a.i ~= b.i then
		return a.i < b.i
	end
	return a.j < b.j or a.j == b.j and a.id < b.id
end

function utils.place(window)
	return ("%g %g %g %g"):format(window.i, window.j, window.w, window.h)
end

-- Layouts: they change the places of a list of windows
function utils.grid(rows)
	return function(windows)
		for n, window in ipairs(windows) do
			window.i, window.j, window.w, window.h = (n - 1) // rows, (n - 1) % rows, 1, 1
		end
	end
end

-- One on the left, the others on top of each other on the right
function utils.main(windows)
	for n, window in ipairs(windows) do
		window.i, window.j, window.w, window.h = 1, n - 2, 1, 1
	end
	windows[1].i, windows[1].j, windows[1].h = 0, 0, math.max(1, #windows - 1)
end

return utils
