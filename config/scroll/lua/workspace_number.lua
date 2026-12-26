-- workspace_number.lua <N>: `workspace number N`, except that pressing it on
-- N only goes back to the previous workspace if that one still exists.
-- scroll would recreate it empty.
local args = ...
local scroll = require("scroll")

local function focused_name()
	return scroll.workspace_get_name(scroll.focused_workspace())
end

if focused_name() ~= args[1] then
	scroll.command(nil, "workspace number " .. args[1])
	return
end

local existing = {}
for _, output in ipairs(scroll.root_get_outputs()) do
	for _, workspace in ipairs(scroll.output_get_workspaces(output)) do
		existing[scroll.workspace_get_name(workspace)] = true
	end
end

scroll.command(nil, "workspace back_and_forth")
if not existing[focused_name()] then
	scroll.command(nil, "workspace back_and_forth")
end
