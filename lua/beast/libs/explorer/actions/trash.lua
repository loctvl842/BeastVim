local config = require("beast.libs.explorer.config")
local confirm = require("beast.libs.confirm")
local ops = require("beast.libs.explorer.ops")
local remove = require("beast.libs.explorer.actions._remove")
local state = require("beast.libs.explorer.state")
local trash_cmd = require("beast.libs.explorer.actions._trash_cmd")

local M = setmetatable({}, {
	__call = function(t, ...)
		return t.run(...)
	end,
})

---@param nodes Beast.Explorer.Node[]
---@param choice integer
local function on_confirm(nodes, choice)
	if choice ~= 1 then
		remove.focus_explorer()
		return
	end
	remove.run(nodes, {
		name = "trash",
		gerund = "Moving to trash",
		past = "Moved to trash",
		noun = "Trash",
		remove = trash_cmd.move,
	})
end

local function prompt(title, description)
	confirm.set_opts({
		min_width = 50,
		max_width = 60,
		button_width = 16,
		description = description,
	})
	return confirm(title, "&Move to Trash\n&Cancel", 1)
end

function M.run()
  -- stylua: ignore
  if not ops.available() then return end

	local node = state.current_node({ show_hidden = config.show_hidden })
  -- stylua: ignore
  if not node then return end
  -- stylua: ignore
  if node.depth == -1 then return end

	local title = string.format('Are you sure you want to delete "%s"?', node.name)
	on_confirm({ node }, prompt(title, "You can restore this file from the Trash."))
end

function M.run_visual()
  -- stylua: ignore
  if not ops.available() then return end

	local nodes_to_delete = remove.visual_nodes({ show_hidden = config.show_hidden })
  -- stylua: ignore
  if #nodes_to_delete == 0 then return end

	local title, description
	if #nodes_to_delete == 1 then
		title = string.format('Are you sure you want to delete "%s"?', nodes_to_delete[1].name)
		description = "You can restore this file from the Trash."
		confirm.set_opts({
			align = "center",
			min_width = 50,
			max_width = 60,
			button_width = 16,
			description = description,
		})
	else
		title = string.format("Are you sure you want to delete the following %d files?\n", #nodes_to_delete)
		for _, node in ipairs(nodes_to_delete) do
			title = title .. "\n   " .. node.name
		end
		description = "You can restore these files from the Trash."
		confirm.set_opts({
			align = "left",
			min_width = 50,
			max_width = 60,
			button_width = 16,
			description = description,
		})
	end
	on_confirm(nodes_to_delete, confirm(title, "&Move to Trash\n&Cancel", 1))
end

return M
