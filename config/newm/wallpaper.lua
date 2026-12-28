-- The wallpaper, drawn by newm: wall.set links to the image. Quickshell gets its colors in theme.state
local wallpaper = {}

local home = os.getenv("HOME")
local folder = home .. "/Pictures/wallpaperCicle"
local thumbnail = home .. "/.config/newm/wall.thumb.png"
local state = home .. "/.config/quickshell/theme.state"
wallpaper.path = home .. "/.config/newm/wall.set"

local function quote(text)
	return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function brightness(name, crop)
	return ([[\( +clone %s -resize 1x1 -format '%s=%%[fx:0.2126*r+0.7152*g+0.0722*b]\n' -write info: +delete \)]]):format(crop, name)
end

-- How bright it is behind the widgets, the colors at the left edge and a small copy, out of decoding it once
local analyze = table.concat({
	"readlink -e " .. quote(wallpaper.path),
	"&& magick -define jpeg:size=2048x2048 " .. quote(wallpaper.path .. "[0]") .. " -strip -resize 25%",
	[[\( +clone -resize 64x64 -write ]] .. quote("png:" .. thumbnail) .. [[ +delete \)]],
	brightness("date", "-gravity North -crop 40%x29%+0+0 +repage"),
	brightness("player", "-gravity South -crop 50%x22%+0+0 +repage -gravity North -crop 100%x55%+0+0 +repage"),
	brightness("system", "-gravity West -crop 9%x50%+0+0 +repage"),
	"-gravity West -crop 8%x100%+0+0 +repage -scale '1x24!' -depth 8 txt:-",
}, " ")

local latest = 0
local function update_colors()
	latest = latest + 1
	local id = latest
	newm.exec(analyze, function(output, status)
		if status ~= 0 or id ~= latest then
			return
		end
		local lines, strip = {}, {}
		local image, measured = output:match("^([^\n]*)\n(.*)")
		for name, value in measured:gmatch("(%l+)=([%d.e+-]+)") do
			table.insert(lines, name .. "=" .. (tonumber(value) > 0.6 and "light" or "dark"))
		end
		for color in measured:gmatch("#%x%x%x%x%x%x") do
			table.insert(strip, color)
		end
		table.insert(lines, "strip=" .. table.concat(strip, ","))
		table.insert(lines, "wall=" .. image)
		table.insert(lines, "thumb=" .. thumbnail)
		-- Quickshell must never read it half done
		local file = assert(io.open(state .. ".tmp", "w"))
		file:write(table.concat(lines, "\n"), "\n")
		file:close()
		assert(os.rename(state .. ".tmp", state))
	end)
end

function wallpaper.set(path)
	newm.exec(("ln -sfn %s %s"):format(quote(path), quote(wallpaper.path)), function(_, status)
		if status == 0 then
			newm.set({ background = { path = wallpaper.path } })
			update_colors()
		end
	end)
end

function wallpaper.next(step)
	local images = [[find %s -type f -regextype posix-extended -iregex '.*\.(jpe?g|png|gif|bmp|tiff|svg|webp)' | sort]]
	newm.exec(("readlink -f %s; "):format(quote(wallpaper.path)) .. images:format(quote(folder)), function(output)
		local paths, at = {}, 0
		local current = output:match("^[^\n]*")
		for path in output:sub(#current + 2):gmatch("[^\n]+") do
			table.insert(paths, path)
			if path == current then
				at = #paths
			end
		end
		if #paths > 0 then
			wallpaper.set(paths[(at - 1 + (step or 1)) % #paths + 1])
		end
	end)
end

-- At startup, with the first image if there is none yet
function wallpaper.start()
	newm.exec("test -e " .. quote(wallpaper.path), function(_, status)
		if status == 0 then
			update_colors()
		else
			wallpaper.next()
		end
	end)
end

return wallpaper
