local t = require("test.testutil")
local n = require("test.helper").n
local m = require("test.libs.markdown.helper")

--- The groups of the screen cell where `text` starts.
local function groups_at(row, col)
	return n.exec_lua(function(r, c)
		vim.cmd("redraw!")
		local names = {}
		for _, item in ipairs(vim.inspect_pos(0, r, c).extmarks) do
			names[#names + 1] = item.opts.hl_group
		end
		return names
	end, row, col)
end

local function cursor()
	return n.exec_lua(function()
		vim.cmd("redraw!")
		return { vim.fn.line("."), vim.fn.screenrow() }
	end)
end

local TABLE = {
	"| Id | Notes | N |",
	"|---|---|--:|",
	"| a | the quick brown fox jumps over the lazy dog | 1 |",
	"| b | short | 22 |",
}

local DRAWN = {
	"┌────┬──────────────────────┬────┐",
	"│ Id │ Notes                │  N │",
	"├────┼──────────────────────┼────┤",
	"│ a  │ the quick brown fox  │  1 │",
	"│    │ jumps over the lazy  │    │",
	"│    │ dog                  │    │",
	"├────┼──────────────────────┼────┤",
	"│ b  │ short                │ 22 │",
	"└────┴──────────────────────┴────┘",
}

t.describe("markdown tables wider than the window", function()
	t.before_each(function()
		m.clear(34, 20)
	end)

	t.it("wraps the text inside the cells, aligned, to the window's width", function()
		m.open(TABLE)
		t.eq(DRAWN, m.rows())
	end)

	t.it("shows bold, code and links in a cell as elsewhere", function()
		m.open({ "| K | V |", "|-|-|", "| k | **bold** `code` [a](b) ~~no~~ and enough to wrap |" })
		local text = table.concat(m.rows(), "\n")
		t.eq(nil, text:find("[*`%[%]~]"))
		t.neq(nil, text:find("bold code a (b) no", 1, true))
		local attrs = n.exec_lua(function()
			vim.cmd("redraw!")
			local function attr(word)
				for row = 1, vim.o.lines do
					local line = ""
					for col = 1, vim.o.columns do
						line = line .. vim.fn.screenstring(row, col)
					end
					local at = line:find(word, 1, true)
					if at then
						return vim.fn.screenattr(row, vim.fn.strdisplaywidth(line:sub(1, at - 1)) + 1)
					end
				end
			end
			return { attr("bold"), attr("code"), attr("and") }
		end)
		t.neq(attrs[3], attrs[1])
		t.neq(attrs[3], attrs[2])
	end)

	t.it("keeps quote bars and list indentation on every line", function()
		m.open({
			"> | Id | Notes |",
			"> |---|---|",
			"> | a | the quick brown fox jumps over the dog |",
			"",
			"- item",
			"",
			"  | Id | Notes |",
			"  |---|---|",
			"  | a | the quick brown fox jumps over the dog |",
		})
		local rows = m.rows()
		local item = 0
		for row, text in ipairs(rows) do
			item = text == "- item" and row or item
		end
		t.eq(true, item > 7)
		for row = 1, item - 2 do
			t.eq("│ ", rows[row]:sub(1, #"│ "))
		end
		for row = item + 2, #rows do
			t.eq("  ", rows[row]:sub(1, 2))
		end
		for _, row in ipairs(rows) do
			t.eq(true, n.fn.strdisplaywidth(row) <= 34)
		end
	end)

	t.it("stays as written when some column cannot have 5 cells", function()
		local cells = ("| a long cell of text "):rep(6) .. "|"
		m.open({ cells, ("|---"):rep(6) .. "|", cells })
		t.eq("| a long cell of text", m.rows()[1]:sub(1, 21))
	end)

	t.it("follows the window's width", function()
		m.open(TABLE)
		m.screen:try_resize(60, 20)
		t.eq("│ a  │ the quick brown fox jumps over the lazy dog │  1 │", m.rows()[4])
		m.screen:try_resize(34, 20)
		t.eq(DRAWN, m.rows())
	end)

	t.it("has one cursor stop per source row", function()
		m.open(vim.list_extend({ "top" }, TABLE))
		local stops = { cursor() }
		for _ = 1, 4 do
			n.feed("j")
			stops[#stops + 1] = cursor()
		end
		t.eq({ { 1, 1 }, { 2, 3 }, { 3, 4 }, { 4, 5 }, { 5, 9 } }, stops)
	end)

	t.it("is raw while typing, and back on the same screen row", function()
		local lines = {}
		for i = 1, 30 do
			lines[i] = "line " .. i
		end
		m.open(vim.list_extend(lines, TABLE))
		n.feed("G")
		n.feed("k")
		local before = cursor()
		n.feed("i")
		t.eq(before, cursor())
		t.eq("| a |", m.rows()[before[2]]:sub(1, 5))
		n.feed("<Esc>")
		t.eq(before, cursor())
		t.eq(DRAWN[4], m.rows()[before[2]])
	end)

	t.describe("a tall row", function()
		local BELOW =
			{ "│ a  │ the quick brown fox  │  1 │", "│    │ jumps over the lazy  │    │", "│    │ dog                  │    │" }

		---@param lines string[] after the table
		local function open(lines)
			m.clear(34, 8)
			local all = {}
			for i = 1, 20 do
				all[i] = "line " .. i
			end
			-- the tall row is line 24, the last of the table
			vim.list_extend(all, { TABLE[1], TABLE[2], TABLE[4], TABLE[3] })
			m.open(vim.list_extend(all, lines))
		end

		--- The last `count` rows of the screen.
		local function bottom(count)
			local rows = m.rows()
			return vim.list_slice(rows, #rows - count + 1)
		end

		local function view()
			return n.exec_lua(function()
				vim.cmd("redraw!")
				local v = vim.fn.winsaveview()
				return { v.lnum, v.topline, v.topfill }
			end)
		end

		t.it("is shown whole when the cursor moves down onto it at the bottom", function()
			open({ "", "after" })
			-- the first screen row of line 24 is the last of the window
			n.feed("23Gzb<C-e>")
			t.eq(BELOW[1], bottom(1)[1])
			n.feed("j")
			t.eq(
				{ BELOW[1], BELOW[2], BELOW[3], "└────┴──────────────────────┴────┘" },
				bottom(4)
			)
			t.eq(24, view()[1])
		end)

		t.it("is shown whole at the end of the file", function()
			open({})
			n.feed("G")
			t.eq(
				{ BELOW[1], BELOW[2], BELOW[3], "└────┴──────────────────────┴────┘" },
				bottom(4)
			)
		end)

		t.it("does not undo scrolling by hand", function()
			open({ "", "1", "2", "3", "4", "5", "6", "7", "8" })
			-- from below the table, so the cursor is pushed up onto the tall row at the bottom, in a window
			-- small enough to cut it off
			n.exec_lua("vim.api.nvim_win_set_height(0, 5)")
			n.feed("30Gzt")
			local passed = false
			for _ = 1, 14 do
				local before = view()
				n.feed("<C-y>")
				local after = view()
				t.eq(true, after[2] < before[2] or after[3] > before[3])
				passed = passed or after[1] == 24
			end
			t.eq(true, passed)
		end)

		t.it("starts at the top of a window it does not fit in", function()
			open({ "", "after" })
			n.exec_lua("vim.api.nvim_win_set_height(0, 3)")
			n.feed("gg")
			n.feed("24G")
			t.eq({ 24, 24, 0 }, view())
		end)
	end)

	t.it("draws a row indented less than the header where the table is", function()
		m.open({ "   | Id | Notes |", "|---|---|", " | a | the quick brown fox jumps over the lazy dog |" })
		for _, row in ipairs(m.rows()) do
			t.eq(true, row:sub(1, 3) == "   " and row:sub(4, 4) ~= " ")
		end
	end)
end)
