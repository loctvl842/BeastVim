local h = require("test.helper")
local t = require("test.testutil")
local n = h.n
local Screen = require("test.functional.ui.screen")

-- What the gutter shows on screen. One letter per mark kind, so the text alone tells them apart:
-- a/c = unstaged add/change, A = staged add, E/W = diagnostics, -/+ = open/closed fold.
t.describe("statuscolumn render", function()
	t.before_each(function()
		h.clear()
		Screen.new(40, 20)
		n.exec_lua(function()
			require("beast.libs.statuscolumn").setup({
				git = { icons = { add = "a", change = "c", delete = "d", topdelete = "t", changedelete = "x", staged_add = "A" } },
				fold = { open = true, icons = { open = "-", close = "+" } },
			})
			local lines = {}
			for i = 1, 12 do
				lines[i] = "line " .. i
			end
			-- a named buffer, so the window gets the lib's defaults (numbers, fold column)
			local path = vim.fn.tempname() .. ".txt"
			vim.fn.writefile(lines, path)
			vim.cmd.edit(vim.fn.fnameescape(path))
			vim.wo.foldmethod = "manual"

			_G.git_ns = vim.api.nvim_create_namespace("beast_git_signs_unstaged")
			local staged = vim.api.nvim_create_namespace("beast_git_signs_staged")
			function _G.git_mark(ns, lnum, hl, priority)
				return vim.api.nvim_buf_set_extmark(0, ns, lnum - 1, 0, { sign_text = "•", sign_hl_group = hl, priority = priority or 6 })
			end
			git_mark(git_ns, 1, "BeastGitAdd")
			git_mark(git_ns, 2, "BeastGitChange")
			git_mark(staged, 3, "BeastGitStagedAdd", 5)
			-- two marks on one line: the higher priority wins
			git_mark(staged, 4, "BeastGitStagedAdd", 5)
			git_mark(git_ns, 4, "BeastGitChange")

			_G.diag_ns = vim.api.nvim_create_namespace("test_diag")
			local severity = vim.diagnostic.severity
			vim.diagnostic.set(diag_ns, 0, {
				{ lnum = 1, col = 0, message = "x", severity = severity.ERROR },
				{ lnum = 4, col = 0, message = "x", severity = severity.WARN },
				{ lnum = 4, col = 0, message = "x", severity = severity.ERROR },
			}, { virtual_text = false, underline = false })

			-- two sibling folds back to back, then a closed one
			vim.cmd("6,7fold | 8,9fold | 10,11fold")
			vim.cmd("6,9foldopen!")
		end)
	end)

	--- The first `width` cells of screen rows `from`..`to`, starting at screen column `col`.
	local function gutter(from, to, col)
		return n.exec_lua(function(first, last, start)
			vim.cmd("redraw!")
			local out = {}
			for row = first, last do
				local cells = {}
				for c = start, start + 7 do
					cells[#cells + 1] = vim.fn.screenstring(row, c)
				end
				out[#out + 1] = table.concat(cells)
			end
			return out
		end, from, to, col or 1)
	end

	t.it("shows diagnostics, numbers, git marks and folds", function()
		t.eq(
			{ "   1 a  ", "E  2 c  ", "   3 A  ", "   4 c  ", "E  5    ", "   6  - ", "   7    ", "   8  - ", "   9    ", "  10  + ", "  12    " },
			gutter(1, 11)
		)
	end)

	t.it("leaves wrapped and virtual rows blank", function()
		n.exec_lua(function()
			vim.api.nvim_buf_set_lines(0, 0, 1, false, { ("word "):rep(12) })
			local ns = vim.api.nvim_create_namespace("virt")
			vim.api.nvim_buf_set_extmark(0, ns, 1, 0, { virt_lines = { { { "v1" } }, { { "v2" } } } })
		end)
		t.eq({ "   1    ", "        ", "E  2 a  ", "        ", "        ", "   3 A  " }, gutter(1, 6))
	end)

	t.it("counts from the cursor with relativenumber, in each window", function()
		n.exec_lua(function()
			vim.cmd("vsplit")
			vim.api.nvim_win_set_cursor(0, { 3, 0 })
			vim.wo.relativenumber = true
		end)
		t.eq({ "   2 a  ", "E  1 c  ", "   3 A  ", "   1 c  ", "E  2    " }, gutter(1, 5))
		t.eq({ "   1 a  ", "E  2 c  ", "   3 A  ", "   4 c  ", "E  5    " }, gutter(1, 5, 22))
	end)

	t.it("shows a mark that was added and drops one that was removed", function()
		gutter(1, 1)
		n.exec_lua(function()
			vim.api.nvim_buf_clear_namespace(0, git_ns, 0, 1)
			git_mark(git_ns, 5, "BeastGitAdd", 30)
		end)
		t.eq({ "   1    ", "E  2 c  ", "   3 A  ", "   4 c  ", "E  5 a  " }, gutter(1, 5))
	end)

	t.it("is blank for an ignored filetype", function()
		n.exec_lua(function()
			vim.bo.filetype = "help"
		end)
		t.eq({ "        ", "        ", "        " }, gutter(1, 3))
	end)

	t.it("shows numbers only in a big file", function()
		n.exec_lua(function()
			require("beast.libs.bigfile.config").setup({ line_length = 3, notify = false })
			local path = vim.fn.tempname() .. ".txt"
			vim.fn.writefile({ "a long enough line", "another long line", "and a third one" }, path)
			vim.cmd.edit(vim.fn.fnameescape(path))
			git_mark(git_ns, 1, "BeastGitAdd")
		end)
		-- sign slots take no room, so the text starts right after the number
		t.eq({ "  1    a", "  2    a", "  3    a" }, gutter(1, 3))
	end)

	t.it("colours each kind of mark differently", function()
		gutter(1, 1)
		t.eq(
			true,
			n.exec_lua(function()
				-- diagnostic on line 2; unstaged add, unstaged change and staged add on lines 1 to 3
				local attrs = { vim.fn.screenattr(2, 1), vim.fn.screenattr(1, 6), vim.fn.screenattr(2, 6), vim.fn.screenattr(3, 6) }
				local seen = {}
				for _, attr in ipairs(attrs) do
					if seen[attr] then
						return false
					end
					seen[attr] = true
				end
				return true
			end)
		)
	end)

	t.it("follows an option or buffer flag changed between redraws", function()
		gutter(1, 1)
		n.exec_lua(function()
			vim.wo.number = false
		end)
		t.eq({ " a  line", "Ec  line" }, gutter(1, 2))
		n.exec_lua(function()
			vim.wo.number = true
			vim.b.beast_statuscolumn_disabled = true
		end)
		-- the column stays, empty
		t.eq({ "       l", "       l" }, gutter(1, 2))
	end)

	t.it("applies a new config without waiting for a redraw", function()
		t.eq(
			{ "", true },
			n.exec_lua(function()
				local stc = require("beast.libs.statuscolumn")
				local function line()
					return vim.api.nvim_eval_statusline(vim.go.statuscolumn, { winid = 0, use_statuscol_lnum = 1 }).str
				end
				vim.bo.filetype = "text"
				vim.cmd("redraw!")
				assert(line() ~= "")
				stc.setup({ ft_ignore = { "text" } })
				local ignored = vim.trim(line())
				stc.setup({})
				return { ignored, vim.trim(line()) ~= "" }
			end)
		)
	end)

	-- the treesitter sticky header evaluates the statuscolumn between redraws
	t.it("sees a number option changed since the last redraw", function()
		t.eq(
			{ "1", "" },
			n.exec_lua(function()
				local function number_of_line_1()
					local str = vim.api.nvim_eval_statusline(vim.go.statuscolumn, { winid = 0, use_statuscol_lnum = 1 }).str
					return str:match("%d+") or ""
				end
				vim.cmd("redraw!")
				local before = number_of_line_1()
				vim.wo.number = false
				return { before, number_of_line_1() }
			end)
		)
	end)
end)
