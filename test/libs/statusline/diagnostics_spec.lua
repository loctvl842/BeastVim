local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("statusline diagnostics", function()
	t.before_each(h.clear)

	---Child-side: for each entry of `sets` (a list of { severity, count } pairs) fill a fresh buffer, then return the
	---fragments the component renders as { text, fg } pairs, plus the icons the component picked.
	local function render(sets)
		return n.exec_lua(function(sets_)
			local ns = vim.api.nvim_create_namespace("statusline-diagnostics-spec")
			for _, counts in ipairs(sets_) do
				local buf = vim.api.nvim_create_buf(true, false)
				vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "x", "x", "x", "x", "x", "x", "x", "x" })
				local list = {}
				for _, pair in ipairs(counts) do
					for i = 1, pair[2] do
						list[#list + 1] = { lnum = #list, col = 0, message = "m" .. i, severity = pair[1] }
					end
				end
				vim.diagnostic.set(ns, buf, list)
			end
			local comp = require("beast.libs.statusline.components.diagnostics")
			local out = {}
			for _, f in ipairs(comp.provider({})) do
				out[#out + 1] = { f.text, f.hl.fg }
			end
			local icons = (Icon and Icon.diagnostics) or { error = "E", warn = "W", info = "I", hint = "H" }
			return { frags = out, icons = icons }
		end, sets)
	end

	t.it("counts every buffer and shows the levels that have diagnostics, the last one without a trailing space", function()
		-- 1 = ERROR, 2 = WARN, 3 = INFO, 4 = HINT; two buffers, so the counts are project-wide.
		local r = render({ { { 1, 2 }, { 2, 1 } }, { { 3, 1 }, { 4, 3 } } })
		t.eq({
			{ r.icons.error .. " 2 ", "accent1" },
			{ r.icons.warn .. " 1 ", "accent2" },
			{ r.icons.info .. " 1 ", "accent5" },
			{ r.icons.hint .. " 3", "accent4" },
		}, r.frags)
	end)

	t.it("hides levels with no diagnostics", function()
		local r = render({ { { 2, 4 } } })
		t.eq({ { r.icons.warn .. " 4", "accent2" } }, r.frags)
	end)

	t.it("renders nothing without diagnostics", function()
		t.eq({}, render({}).frags)
	end)
end)
