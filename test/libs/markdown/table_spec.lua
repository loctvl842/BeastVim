local t = require("test.testutil")
local n = require("test.helper").n
local m = require("test.libs.markdown.helper")

t.describe("markdown tables", function()
	t.before_each(function()
		m.clear(40, 14)
	end)

	t.it("fits columns to what is visible, aligns and boxes them", function()
		m.open({ "| L | Center | R |", "|:--|:-:|--:|", "| `x` | [a](b) | 1 |", "| longer | **y** | |" })
		t.eq({
			"┌────────┬────────┬───┐",
			"│ L      │ Center │ R │",
			"├────────┼────────┼───┤",
			"│ x      │ a (b)  │ 1 │",
			"├────────┼────────┼───┤",
			"│ longer │   y    │   │",
			"└────────┴────────┴───┘",
		}, m.rows())
	end)

	t.it("draws the top border on the first line and the bottom one on the last", function()
		m.open({ "|a|", "|-|", "|b|" })
		t.eq({ "┌───┐", "│ a │", "├───┤", "│ b │", "└───┘" }, m.rows())
		n.feed("Gggj")
		t.eq("┌───┐", m.rows()[1])
	end)

	t.it("keeps extra cells and escaped pipes, and fills missing ones", function()
		m.open({ "| a | b |", "|---|---|", "| 1 | 2 | 3 |", "| \\| |", "x | y" })
		t.eq({
			"┌───┬───────┐",
			"│ a │ b     │",
			"├───┼───────┤",
			"│ 1 │ 2 | 3 │",
			"├───┼───────┤",
			"│ | │       │",
			"├───┼───────┤",
			"│ x │ y     │",
			"└───┴───────┘",
		}, m.rows())
	end)

	t.it("works without outer pipes, in quotes and in lists", function()
		m.open({ "> a | b", "> --|--", "> 1 | 2", "", "- item", "", "  | c |", "  |---|" })
		t.eq({
			"│ ┌───┬───┐",
			"│ │ a │ b │",
			"│ ├───┼───┤",
			"│ │ 1 │ 2 │",
			"│ └───┴───┘",
			"",
			"- item",
			"",
			"  ┌───┐",
			"  │ c │",
			"  ├───┤",
			"  └───┘",
		}, m.rows())
	end)

	t.it("lines up a row that is indented further than the header", function()
		m.open({ "a | b", "--|--", "\t1 | 2" })
		t.eq(
			{ "┌───┬───┐", "│ a │ b │", "├───┼───┤", "│ 1 │ 2 │", "└───┴───┘" },
			m.rows()
		)
	end)

	t.it("measures wide characters", function()
		m.open({ "| 漢字 |", "|---|", "| ab |" })
		t.eq({ "┌──────┐", "│ 漢字 │", "├──────┤", "│ ab   │", "└──────┘" }, m.rows())
	end)

	-- too many columns for 40 cells, even wrapped
	local WIDE = { "| Name | Description |" .. (" abcdef |"):rep(5), "|---|---|" .. ("---|"):rep(5), "| one | two |", "", "|s|", "|-|" }

	t.it("leaves a table that cannot be wrapped as written, and draws the others", function()
		m.open(WIDE)
		local rows = m.rows()
		t.eq("| Name | Description |", rows[1]:sub(1, 22))
		t.eq("┌───┐", rows[#rows - 3])
	end)

	t.it("redraws it when the window gets wide enough or stops wrapping", function()
		m.open(WIDE)
		m.screen:try_resize(100, 14)
		t.eq("│ Name │ Description │ abcdef │", m.rows()[2]:sub(1, #"│ Name │ Description │ abcdef │"))
		m.screen:try_resize(40, 14)
		t.eq("| Name | Description |", m.rows()[1]:sub(1, 22))
		n.exec_lua("vim.cmd('set nowrap')")
		t.eq("│ Name │ Description", m.rows()[2]:sub(1, #"│ Name │ Description"))
	end)

	t.it("lets the narrowest wrapping window decide", function()
		m.screen:try_resize(100, 14)
		m.open(WIDE)
		t.eq("│", m.rows()[2]:sub(1, #"│"))
		n.exec_lua("vim.cmd('30vsplit')")
		t.eq("| Name |", m.rows()[1]:sub(1, 8))
	end)

	t.it("keeps the right border in place when a row has trailing blanks and no closing pipe", function()
		m.open({ "a | b", "--|--", "x | y      " })
		t.eq(
			{ "┌───┬───┐", "│ a │ b │", "├───┼───┤", "│ x │ y │", "└───┴───┘" },
			m.rows()
		)
	end)

	t.it("hides the indentation of a row that is indented more than the table", function()
		m.open({ "|a|b|", " |--|--|", "  |c|d|" })
		t.eq(
			{ "┌───┬───┐", "│ a │ b │", "├───┼───┤", "│ c │ d │", "└───┴───┘" },
			m.rows()
		)
	end)

	t.it("draws rows indented less than the header where the table is", function()
		m.open({ "   | Identifier | Notes |", "|---|---|", " | a | b |", "| c | d |" })
		for _, row in ipairs(m.rows()) do
			t.eq(true, row:sub(1, 3) == "   " and row:sub(4, 4) ~= " ")
		end
	end)
end)
