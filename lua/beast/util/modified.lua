---@class beast.util.modified
local M = {}

-- 0.13 removed BufModifiedSet (neovim#35610) in favor of `OptionSet modified`.
-- That OptionSet is deferred to the next event-loop tick and runs with the
-- modified buffer current; <abuf> is not set. On 0.12 OptionSet does not fire
-- for 'modified' edits, so BufModifiedSet is the only working event there.
local has_buf_modified_set = vim.fn.exists("##BufModifiedSet") == 1

--- Run `callback(buf)` whenever a buffer's 'modified' flag changes.
---@param group integer augroup id
---@param callback fun(buf: integer)
function M.on_change(group, callback)
	if has_buf_modified_set then
		-- TODO(nvim-0.13): drop this BufModifiedSet branch and the suppression once 0.13 is the minimum
		-- supported version, the event was removed in favor of `OptionSet modified` (neovim#35610)
		---@diagnostic disable-next-line: param-type-mismatch
		vim.api.nvim_create_autocmd("BufModifiedSet", {
			group = group,
			callback = function(args)
				callback(args.buf)
			end,
		})
	else
		vim.api.nvim_create_autocmd("OptionSet", {
			group = group,
			pattern = "modified",
			callback = function()
				callback(vim.api.nvim_get_current_buf())
			end,
		})
	end
end

return M
