local m = require("test.libs.markdown.helper")
local t = require("test.testutil")

t.describe("markdown lists and separators", function()
	t.before_each(function()
		m.clear(30, 14)
	end)

	t.it("shows every bullet as -", function()
		m.open({ "- a", "* b", "+ c", "" })
		t.eq({ "- a", "- b", "- c" }, m.rows())
	end)

	t.it("shows the counted number and keeps the start", function()
		m.open({ "1. one", "1. two", "1. three", "", "text", "", "5) five", "6) six" })
		t.eq({ "1. one", "2. two", "3. three", "", "text", "", "5. five", "6. six" }, m.rows())
	end)

	t.it("counts 1. a. i. by numbered parents only", function()
		m.open({ "1. a", "   1. b", "   2. b2", "      1. c", "         1. d", "- x", "  1. y" })
		t.eq({ "1. a", "   a. b", "   b. b2", "      i. c", "         1. d", "- x", "  1. y" }, m.rows())
	end)

	t.it("draws tasks, and leaves other marks as written", function()
		m.open({ "- [ ] open", "- [x] done", "- [X] done", "- [-] half" })
		t.eq({ "- ☐ open", "- ☑ done", "- ☑ done", "- [-] half" }, m.rows())
	end)

	t.it("indents wrapped rows under the item's text", function()
		m.open({ "- a long list item that has to wrap onto rows", "  1. a nested one that also has to wrap over", "" })
		t.eq({
			"- a long list item that has",
			"  to wrap onto rows",
			"  1. a nested one that also",
			"     has to wrap over",
		}, m.rows())
	end)

	t.it("draws a separator over half the window", function()
		m.open({ "---", "", "***", "", "> ___", "", "<!-- note -->" })
		local rule = ("─"):rep(15)
		t.eq({ rule, "", rule, "", "│ " .. rule, "", "<!-- note -->" }, m.rows())
	end)

	t.it("indents wrapped rows of a task under its text, not its box", function()
		m.open({ "- [ ] a long task that has to wrap onto more rows", "1. [x] a done one that has to wrap over too" })
		local rows = m.rows()
		local function indent(row)
			return #row:match("^ *")
		end
		t.eq(4, indent(rows[2]))
		t.eq("1.", rows[3]:sub(1, 2))
		t.eq(5, indent(rows[4]))
	end)
end)
