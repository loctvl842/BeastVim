-- Shared by the markdown specs: a child Nvim with the lib set up and a screen to read.
local h = require("test.helper")
local n = h.n
local Screen = require("test.functional.ui.screen")

local M = {}

---@param width? integer
---@param height? integer
function M.clear(width, height)
	h.clear()
	M.screen = Screen.new(width or 40, height or 10)
	n.exec_lua(function()
		vim.o.laststatus = 0
		vim.o.ruler = false
		vim.o.showmode = false
		vim.o.showcmd = false
		package.loaded["beast"] = {
			apply_highlights = function(mod)
				for name, value in pairs(require(mod).get()) do
					vim.api.nvim_set_hl(0, name, value)
				end
			end,
		}
		-- `require("markdown")` (BeastVim/markdown, plugins/lang.lua) looks like the same file to LuaLS
		---@diagnostic disable-next-line: different-requires
		require("beast.libs.markdown").setup()
	end)
end

---@param lines string[]
function M.open(lines)
	n.exec_lua(function(content)
		vim.api.nvim_buf_set_lines(0, 0, -1, false, content)
		vim.bo.filetype = "markdown"
	end, lines)
end

--- The text rows of the screen after a redraw, without trailing blanks.
---@return string[]
function M.rows()
	return n.exec_lua(function()
		vim.cmd("redraw!")
		local rows = {}
		for row = 1, vim.o.lines - vim.o.cmdheight do
			local cells = {}
			for col = 1, vim.o.columns do
				cells[#cells + 1] = vim.fn.screenstring(row, col)
			end
			rows[#rows + 1] = (table.concat(cells):gsub("%s+$", ""))
		end
		while rows[#rows] == "~" or rows[#rows] == "" do
			rows[#rows] = nil
		end
		return rows
	end)
end

return M
