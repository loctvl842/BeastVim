local config = require("beast.libs.explorer.config")
local confirm = require("beast.libs.confirm")
local ops = require("beast.libs.explorer.ops")
local remove = require("beast.libs.explorer.actions._remove")
local state = require("beast.libs.explorer.state")

local M = setmetatable({}, {
	__call = function(t, ...)
		return t.run(...)
	end,
})

--- `rm -rf` does not follow symbolic links, same as `vim.fn.delete(path, "rf")`.
---@param path string
---@return boolean ok, string? err
local function rm(path)
	local r = ops.system({ "rm", "-rf", "--", path })
	return r.code == 0, vim.trim(r.stderr or "")
end

---@param nodes Beast.Explorer.Node[]
---@param choice integer -- 1=confirmed, anything else=cancelled
local function on_confirm(nodes, choice)
	if choice ~= 1 then
		remove.focus_explorer()
		return
	end
	remove.run(nodes, { name = "delete", gerund = "Deleting", past = "Deleted", noun = "Delete", remove = rm })
end

function M.run()
  -- stylua: ignore
  if not ops.available() then return end

	local node = state.current_node({ show_hidden = config.show_hidden })
  -- stylua: ignore
  if not node then return end

  -- cannot delete root
  -- stylua: ignore
  if node.depth == -1 then return end

	local title = string.format('Are you sure you want to delete "%s"?', node.name)
	confirm.set_opts({ min_width = 50, max_width = 60, button_width = 12 })
	on_confirm({ node }, confirm(title, "&Remove\n&Cancel", 2))
end

function M.run_visual()
  -- stylua: ignore
  if not ops.available() then return end

	local nodes_to_delete = remove.visual_nodes({ show_hidden = config.show_hidden })
  -- stylua: ignore
  if #nodes_to_delete == 0 then return end

	local title = string.format('Are you sure you want to delete "%s"?', nodes_to_delete[1].name)
	if #nodes_to_delete > 1 then
		title = string.format(" Are you sure you want to delete the following %d files?\n", #nodes_to_delete)
		for _, node in ipairs(nodes_to_delete) do
			title = title .. "\n   " .. node.name
		end
	end
	confirm.set_opts({
		align = #nodes_to_delete > 1 and "left" or "center",
		min_width = 50,
		max_width = 60,
		button_width = 12,
	})
	on_confirm(nodes_to_delete, confirm(title, "&Remove\n&Cancel", 2))
end

return M
