local F = require("test.libs.finder.helpers.finder")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Resizing the terminal re-lays the list rows out for the new width (docs/dev-specs/finder-resize-reflow.md).

local LONG = "feat(finder): " .. string.rep("long subject ", 10)

---Open a picker over a source that cuts its rows to the width it is given, in a terminal `columns` wide.
---@param columns integer
local function open(columns)
	n.exec_lua(function(columns, long)
		vim.o.columns = columns
		FH.list_source("zz", { long .. "1", long .. "2", long .. "3" }, {
			format = function(item, width)
				local text = item.text
				if #text > width - 4 then
					text = text:sub(1, width - 7) .. "..."
				end
				return { { text = text, hl = "Normal" } }
			end,
		})
	end, columns, LONG)
	F.open("zz")
	n.exec_lua(function()
		FH.wait(function()
			return FH.has_row("feat(finder)")
		end, 2000)
	end)
	-- Let the matcher finish its last render, so none is left to run after the resize.
	F.settle(300)
end

---Resize the terminal and run the picker's relayout, as VimResized does.
---@param columns integer
local function resize(columns)
	n.exec_lua(function(columns)
		vim.o.columns = columns
		require("beast.libs.finder.session").current():relayout()
	end, columns)
	F.settle()
end

---@return string
local function first_row()
	return F.rows()[1] or ""
end

t.describe("finder relayout", function()
	t.before_each(F.setup)

	t.after_each(function()
		F.close()
	end)

	t.it("shows more of a cut row after the terminal is widened", function()
		open(80)
		local narrow = first_row()
		t.eq("...", narrow:sub(-3))
		resize(200)
		local wide = first_row()
		t.eq(true, #wide > #narrow)
	end)

	t.it("cuts rows again after the terminal is narrowed", function()
		open(200)
		local wide = first_row()
		resize(80)
		local narrow = first_row()
		t.eq(true, #narrow < #wide)
		t.eq("...", narrow:sub(-3))
	end)

	t.it("keeps the query and the selected row across a resize", function()
		open(80)
		F.type("long")
		n.exec_lua(function()
			require("beast.libs.finder.session").current().view.list.cursor = 2
		end)
		resize(200)
		t.eq("long", F.prompt():match("long"))
		t.eq(
			2,
			n.exec_lua(function()
				return require("beast.libs.finder.session").current().view.list.cursor
			end)
		)
	end)
end)
