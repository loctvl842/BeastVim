local h = require("test.helper")
local m = require("test.libs.markdown.helper")
local t = require("test.testutil")
local n = h.n

-- The sticky context header of a drawn markdown file is drawn the same way as the file.

local QUERIES = "test/libs/treesitter/fixtures/context_highlight"
local SOURCE = { "# Title", "## Use `code` and **bold**" }

---@return string[]
local function document()
	local lines = vim.list_extend({}, SOURCE)
	lines[#lines + 1] = ""
	for i = 1, 30 do
		vim.list_extend(lines, { "text " .. i, "" })
	end
	return lines
end

--- Whether the header window is open.
local function is_open()
	return n.exec_lua(function()
		for _, win in ipairs(vim.api.nvim_list_wins()) do
			if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "beast-treesitter-context" then
				return true
			end
		end
		return false
	end)
end

--- Wait for the header to be open and its two rows to read `expected`: it updates on a timer.
---@param expected string[]
local function header(expected)
	t.retry(nil, 2000, function()
		t.eq(true, is_open())
		t.eq(expected, vim.list_slice(m.rows(), 1, 2))
	end)
end

t.describe("markdown in the sticky context header", function()
	local drawn ---@type string[] the two headings as the file shows them

	t.before_each(function()
		m.clear(40, 10)
		n.exec_lua(function(queries)
			require("beast.libs.treesitter.install").get_install_dir = function()
				return vim.fn.getcwd() .. "/" .. queries
			end
			require("beast.libs.treesitter.config").setup({ context = { line_numbers = false } })
		end, QUERIES)
		m.open(document())
		-- the config highlights with treesitter, which the header replays
		n.exec_lua(function()
			vim.treesitter.start(0, "markdown")
		end)
		drawn = vim.list_slice(m.rows(), 1, 2)
		n.exec_lua(function()
			require("beast.libs.treesitter.context").enable()
		end)
		n.feed("G")
	end)

	t.it("shows headings as the file does, without their marks", function()
		t.eq(nil, drawn[1]:find("#", 1, true))
		header(drawn)
	end)

	t.it("is raw while typing and drawn again after", function()
		header(drawn)
		n.feed("i")
		header(SOURCE)
		n.feed("<Esc>")
		header(drawn)
	end)

	t.it("follows a heading that changes", function()
		header(drawn)
		n.exec_lua(function()
			vim.api.nvim_buf_set_lines(0, 0, 1, false, { "# Renamed" })
		end)
		header({ (drawn[1]:gsub("Title", "Renamed")), drawn[2] })
	end)
end)
