local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("markdown table layout", function()
	t.before_each(h.clear)

	local function widths(natural, room)
		return n.exec_lua(function(a, b)
			return require("beast.libs.markdown.build.layout").widths(a, b) or "none"
		end, natural, room)
	end

	--- The wrapped lines of `chunks` as `text` and, per line, its chunks.
	local function wrap(chunks, width)
		return n.exec_lua(function(a, b)
			local lines = require("beast.libs.markdown.build.layout").wrap(a, b)
			return vim.tbl_map(function(line)
				local text = {}
				for _, chunk in ipairs(line.chunks) do
					text[#text + 1] = chunk[1]
				end
				return { table.concat(text), line.width, line.chunks }
			end, lines)
		end, chunks, width)
	end

	local function texts(chunks, width)
		return vim.tbl_map(function(line)
			return line[1]
		end, wrap(chunks, width))
	end

	t.describe("column widths", function()
		t.it("keeps short columns whole and shares the rest by the square root of the long ones", function()
			t.eq({ 10, 11, 17, 59 }, widths({ 10, 11, 250, 3000 }, 97))
		end)

		t.it("uses all the room", function()
			local got = widths({ 40, 90, 160 }, 61)
			t.eq(61, got[1] + got[2] + got[3])
		end)

		t.it("gives a wide column at least 5", function()
			t.eq({ 5, 25 }, widths({ 16, 10000 }, 30))
		end)

		t.it("never makes a column wider than its text", function()
			t.eq({ 20, 80 }, widths({ 20, 200 }, 100))
		end)

		t.it("gives up when some column cannot have 5", function()
			t.eq("none", widths({ 20, 20, 20 }, 14))
			t.eq({ 5, 5, 5 }, widths({ 20, 20, 20 }, 15))
			t.eq({ 1, 5 }, widths({ 1, 20 }, 6))
		end)
	end)

	t.describe("wrapping", function()
		t.it("breaks between words and drops the blank at the break", function()
			t.eq({ "one two", "three", "four" }, texts({ { "one two three four", {} } }, 7))
		end)

		t.it("breaks inside a word only when it is longer than the width", function()
			t.eq({ "see", "https:", "//a.bc", "now" }, texts({ { "see https://a.bc now", {} } }, 6))
		end)

		t.it("keeps the groups of every piece, in a word made of several", function()
			local lines = wrap({ { "a ", {} }, { "bold", { "B" } }, { "ish", {} } }, 20)
			t.eq({ { "a", {} }, { " ", {} }, { "bold", { "B" } }, { "ish", {} } }, lines[1][3])
			t.eq(9, lines[1][2])
		end)

		t.it("measures wide characters and turns tabs into blanks", function()
			t.eq({ "漢字", "漢字" }, texts({ { "漢字漢字", {} } }, 5))
			t.eq({ "a b" }, texts({ { "a\tb", {} } }, 5))
		end)

		t.it("gives one empty line for nothing", function()
			t.eq({ "" }, texts({}, 5))
		end)
	end)
end)
