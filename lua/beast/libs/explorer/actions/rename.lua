local clipboard = require("beast.libs.explorer.clipboard")
local config = require("beast.libs.explorer.config")
local prompt = require("beast.libs.explorer.prompt")
local state = require("beast.libs.explorer.state")
local ui = require("beast.libs.explorer.ui")

local uv = vim.uv
local log = Log.get("explorer")

local M = setmetatable({}, {
	__call = function(t, ...)
		return t.run(...)
	end,
})

function M.run()
	local node = state.current_node({ show_hidden = config.show_hidden })
  -- stylua: ignore
  if not node then return end
  -- stylua: ignore
  if node.depth == -1 then return end -- cannot rename root

	prompt.overlay(node, function(input)
		if input == node.name then
			return
		end

		local parent_path = node.parent or vim.fs.dirname(node.path)
		local new_path = parent_path .. "/" .. input

		if uv.fs_stat(new_path) then
			Toast("Already exists: " .. input, vim.log.levels.WARN, { title = "Explorer" })
			return false
		end

		return function()
			local ok, err = uv.fs_rename(node.path, new_path)
			if not ok then
				log.error("rename failed", { path = node.path, err = err })
				Toast("Rename failed: " .. (err or "unknown error"), vim.log.levels.ERROR, { title = "Explorer" })
				return
			end

			-- Update any open buffers pointing to the old path
			for _, buf in ipairs(vim.api.nvim_list_bufs()) do
				if vim.api.nvim_buf_is_loaded(buf) then
					local buf_name = vim.api.nvim_buf_get_name(buf)
					if buf_name == node.path or buf_name:find(node.path .. "/", 1, true) == 1 then
						local new_name = new_path .. buf_name:sub(#node.path + 1)
						vim.api.nvim_buf_set_name(buf, new_name)
					end
				end
			end

			clipboard.clear() -- avoid side-effect from clipboard
			state.clipboard = nil
			state.tree:refresh(parent_path)
			ui.render(function()
				ui.focus_path(new_path)
			end)
		end
	end)
end

return M
