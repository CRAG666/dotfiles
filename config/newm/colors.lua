-- The hues of the accents of eyes, for whichever theme eyes-theme has chosen. Not as dark as its light ones and more
-- vivid than its dark ones: those are text on a window, these have to stand out from the wallpaper as well
local utils = require("utils")

local themes = {
	light = {
		border = { "#0880e8", "#0e9483" },
		root_border = { "#db423c", "#ca5a0b" },
		blocks = { "#4ea1fd", "#62b72a", "#e2840f", "#ff6367", "#ad81fd", "#01b7a3" },
		shadow = "#1b201a",
	},
	dark = {
		border = { "#65b4fd", "#14c9b4" },
		root_border = { "#fa897c", "#f19450" },
		blocks = { "#8fc2fd", "#94d275", "#fda856", "#fea09d", "#c7adff", "#20dbc3" },
		shadow = "#000000",
	},
}

return function()
	return themes[utils.read_line(utils.home .. "/.config/eyes/mode")] or themes.dark
end
