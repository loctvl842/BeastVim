local config = require("beast.libs.explorer.config")
local confirm = require("beast.libs.confirm")
local remove = require("beast.libs.explorer.actions._remove")
local state = require("beast.libs.explorer.state")
local trash_cmd = require("beast.libs.explorer.actions._trash_cmd")
local ui = require("beast.libs.explorer.ui")

local log = Log.get("explorer")

local M = setmetatable({}, {
	__call = function(t, ...)
		return t.run(...)
	end,
})

---@param choice integer
---@param node table
local function on_confirm(choice, node)
	if choice ~= 1 then
		if state.view and state.view:is_valid() then
			pcall(vim.api.nvim_set_current_win, state.view.win)
		end
		return
	end

	local path = node.path
	local parent_path = node.parent
	local target_buf = vim.fn.bufnr(path)

	local fallback_buf = nil
	if target_buf > 0 and vim.api.nvim_buf_is_valid(target_buf) then
		fallback_buf = remove.fallback_from_deleted_buffer(target_buf)
	end

	local ok, err = trash_cmd.move(path)
	if not ok then
		log.error("trash failed", { path = path, err = err })
		Toast("Failed to move to trash: " .. node.name .. "\n" .. (err or ""), vim.log.levels.ERROR, { title = "Explorer" })
		return
	end

	if target_buf > 0 and vim.api.nvim_buf_is_valid(target_buf) then
		pcall(vim.api.nvim_buf_delete, target_buf, { force = true })
	end

	if parent_path then
		state.tree:refresh(parent_path)
	end

	local fallback_path = fallback_buf and vim.api.nvim_buf_get_name(fallback_buf) or nil
	if fallback_path and fallback_path ~= "" then
		pcall(ui.focus_path, fallback_path)
	end
	ui.render(function()
		if state.view and state.view:is_valid() then
			pcall(vim.api.nvim_set_current_win, state.view.win)
		end
	end)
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
	local node = state.current_node({ show_hidden = config.show_hidden })
  -- stylua: ignore
  if not node then return end
  -- stylua: ignore
  if node.depth == -1 then return end

	local title = string.format('Are you sure you want to delete "%s"?', node.name)
	on_confirm(prompt(title, "You can restore this file from the Trash."), node)
end

function M.run_visual()
	local nodes_to_delete = remove.visual_nodes({ show_hidden = config.show_hidden })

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
	local choice = confirm(title, "&Move to Trash\n&Cancel", 1)
	for _, node in ipairs(nodes_to_delete) do
		on_confirm(choice, node)
	end
end

return M
