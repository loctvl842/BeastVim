local config = require("beast.libs.explorer.config")
local confirm = require("beast.libs.confirm")
local remove = require("beast.libs.explorer.actions._remove")
local state = require("beast.libs.explorer.state")
local ui = require("beast.libs.explorer.ui")

local log = Log.get("explorer")

local M = setmetatable({}, {
	__call = function(t, ...)
		return t.run(...)
	end,
})

---@param choice integer -- 1=confirmed, anything else=cancelled
---@param node table
local function on_confirm(choice, node)
	if choice ~= 1 then
		-- Return focus to the explorer
		if state.view and state.view:is_valid() then
			pcall(vim.api.nvim_set_current_win, state.view.win)
		end
		return
	end

	local path = node.path
	local parent_path = node.parent
	local target_buf = vim.fn.bufnr(path)

	-- Resolve fallback before touching any windows (alternate buffer changes after switch).
	local fallback_buf = nil
	if target_buf > 0 and vim.api.nvim_buf_is_valid(target_buf) then
		fallback_buf = remove.fallback_from_deleted_buffer(target_buf)
	end

	-- Delete from filesystem
	local ret = vim.fn.delete(path, "rf")
	if ret ~= 0 then
		log.error("delete failed", { path = path })
		Toast("Failed to delete: " .. node.name, vim.log.levels.ERROR, { title = "Explorer" })
		return
	end

	-- Wipe the buffer so it doesn't linger in memory
	if target_buf > 0 and vim.api.nvim_buf_is_valid(target_buf) then
		pcall(vim.api.nvim_buf_delete, target_buf, { force = true })
	end

	-- Refresh the parent in the tree and re-render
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

function M.run()
	local node = state.current_node({ show_hidden = config.show_hidden })
  -- stylua: ignore
  if not node then return end

  -- cannot delete root
  -- stylua: ignore
  if node.depth == -1 then return end

	local title = string.format('Are you sure you want to delete "%s"?', node.name)
	confirm.set_opts({ min_width = 50, max_width = 60, button_width = 12 })
	local choice = confirm(title, "&Remove\n&Cancel", 2)
	on_confirm(choice, node)
end

function M.run_visual()
	local nodes_to_delete = remove.visual_nodes({ show_hidden = config.show_hidden })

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
	local choice = confirm(title, "&Remove\n&Cancel", 2)
	for _, node in ipairs(nodes_to_delete) do
		on_confirm(choice, node)
	end
end

return M
