local t = require("test.testutil")
local n = require("test.helper").n
local m = require("test.libs.markdown.helper")

--- A row ending in a right aligned label, in a 30 column window.
local function labelled(label)
	return (" "):rep(30 - 1 - vim.fn.strdisplaywidth(label)) .. label
end

t.describe("markdown code blocks and front matter", function()
	t.before_each(function()
		m.clear(30, 14)
	end)

	t.it("turns the fences into a label row and a blank row", function()
		m.open({ "```python", "x = 1", "```", "after" })
		t.eq({ labelled("■ Python"), " x = 1", "", "after" }, m.rows())
	end)

	t.it("shows the other words of the fence, and any language it has no name for", function()
		m.open({ '~~~sh title="a"', "ls", "~~~", "```rust", "```", "```", "p", "```" })
		t.eq({ labelled('■ Shell title="a"'), " ls", "", labelled("■ rust"), "", "", " p" }, m.rows())
	end)

	t.it("treats an unclosed fence as code to the end", function()
		m.open({ "```lua", "a", "", "# not a heading" })
		t.eq({ labelled("■ lua"), " a", "", " # not a heading" }, m.rows())
	end)

	t.it("stays where its list or quote starts", function()
		m.open({ "- item", "  ```sh", "  ls", "  ```", "", "> ```sh", "> ls", "> ```" })
		t.eq({ "- item", labelled("■ Shell"), "   ls", "", "", "│" .. labelled("■ Shell"):sub(2), "│  ls", "│" }, m.rows())
	end)

	t.it("gives indented code a background and no label", function()
		m.open({ "text", "", "    code", "", "end" })
		t.eq({ "text", "", "    code", "", "end" }, m.rows())
		t.eq(true, n.exec_lua("return vim.fn.screenattr(3, 20) ~= vim.fn.screenattr(1, 20)"))
	end)

	t.it("has one straight right edge, with short and wrapped lines alike", function()
		m.open({ "```sh", "ls", ("abcd "):rep(12), "```", "after" })
		local rows = m.rows()
		t.eq("after", rows[#rows])
		local edge, outside = n.exec_lua(function(count)
			local attrs = {}
			for row = 1, count - 1 do
				attrs[row] = vim.fn.screenattr(row, vim.o.columns)
			end
			return attrs, vim.fn.screenattr(count, vim.o.columns)
		end, #rows)
		for row = 1, #rows - 1 do
			t.eq(edge[1], edge[row])
		end
		t.neq(outside, edge[1])
	end)

	t.it("never covers text of a line that wraps", function()
		m.open({ "```", ("abcd "):rep(12), "```" })
		local text = table.concat(m.rows(), " ")
		t.eq(12, select(2, text:gsub("abcd", "")))
	end)

	t.it("draws front matter as a block, only at the top", function()
		m.open({ "---", "name: x", "# y", "---", "", "+++", "a = 1", "+++" })
		local rows = m.rows()
		t.eq({ "", " name: x", " # y", "" }, { rows[1], rows[2], rows[3], rows[4] })
		t.eq("+++", rows[6])
	end)

	t.it("leaves a markdown block as written: it is code like any other", function()
		m.open({ "```markdown", "# head", "**b** `c`", "- a", "---", "```" })
		t.eq({ labelled("■ markdown"), " # head", " **b** `c`", " - a", " ---" }, m.rows())
	end)
end)
