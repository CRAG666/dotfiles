-- The accents of eyes and eyes-dark, whichever eyes-theme has chosen
local themes = {
	light = {
		focused = "#003567",
		selected = "#193e00",
		urgent = "#423500",
		pinned = "#630005",
		second = "#003d35",
		sticky = "#5c2400",
	},
	dark = {
		focused = "#69c1fc",
		selected = "#bfe6a1",
		urgent = "#f1de95",
		pinned = "#ffbab1",
		second = "#95ded1",
		sticky = "#f7bc95",
	},
}

local file = io.open(os.getenv("HOME") .. "/.config/eyes/mode")
local mode = file and file:read("l")
if file then
	file:close()
end
return themes[mode] or themes.dark
