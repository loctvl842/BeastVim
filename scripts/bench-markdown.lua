-- =========================================================================
-- Bench: beast.libs.markdown redraw of a whole file
-- =========================================================================
--   nvim --clean --headless -l scripts/bench-markdown.lua
--
-- Measures the path a user waits on: leaving insert mode, which drops the marks and builds and
-- applies them again for a 1,000 line file with every element. Scrolling and typing cost nothing:
-- the marks are persistent and raw modes have none.
-- Exit code: 0 PASS, 1 FAIL (threshold), 2 setup error.
-- =========================================================================

local FAIL_THRESHOLD_MS = 30
local LINES = 1000
local RUNS = 20

vim.opt.runtimepath:prepend(vim.fn.getcwd())
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path
_G.Util = require("beast.util")
_G.Theme = Util.mod("beast.theme")
local function noop() end
_G.Log = {
	get = function()
		return { trace = noop, debug = noop, info = noop, warn = noop, error = error }
	end,
}
package.loaded["beast"] = { apply_highlights = noop }

local BLOCK = {
	"## Section with `code`",
	"",
	"Some **bold**, *italic* and ~~struck~~ text with a [link](https://example.com/docs) and https://bare.example.",
	"",
	"> [!NOTE]",
	"> A quoted line.",
	"",
	"1. first",
	"   1. nested",
	"- [ ] task",
	"",
	"---",
	"",
	"| Name | Value |",
	"|:-----|------:|",
	"| one  | 1     |",
	"| two  | 2     |",
	"",
	"```lua",
	"local x = 1",
	"```",
	"",
}
local lines = {}
while #lines < LINES do
	vim.list_extend(lines, BLOCK)
end

-- one long list: numbering must not cost more per item as the list grows
for i = 1, 500 do
	lines[#lines + 1] = i .. ". item"
end

-- a table wider than the window, shaped like `nvim-0.13/TRACKER.md` (30 rows, 18,000 characters, the
-- longest row about 3,000): long cells are wrapped
local TRACKER = { "| Lib | Status | Scopes | Notes |", "|---|---|---|---|" }
for i = 1, 30 do
	local note = ("measured `vim.api` calls: **faster** by 2x, see [the spec](docs/spec.md); "):rep(i % 6 == 0 and 30 or 4)
	TRACKER[#TRACKER + 1] = ("| lib%d | done | lib%d-cleanup (#%d) merged | %s |"):format(i, i, i, note)
end

local ok, markdown = pcall(require, "beast.libs.markdown")
if not ok then
	io.stderr:write("BENCH ERROR could not load beast.libs.markdown: " .. tostring(markdown) .. "\n")
	os.exit(2)
end
vim.cmd("filetype on")
markdown.setup()
vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
vim.bo.filetype = "markdown"

local ns = vim.api.nvim_get_namespaces()["beast.libs.markdown"]
local marks = #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {})
if marks == 0 then
	io.stderr:write("BENCH ERROR nothing was drawn, the numbers would mean nothing\n")
	os.exit(2)
end

vim.api.nvim_win_set_cursor(0, { math.floor(#lines / 2), 0 })
local samples = {}
for i = 1, RUNS do
	collectgarbage("collect")
	-- an edit, so the marks are built again and not only re-applied
	vim.api.nvim_buf_set_lines(0, 0, 1, false, { "## Section " .. i })
	local t0 = vim.uv.hrtime()
	vim.api.nvim_feedkeys("i\27", "x", false)
	samples[#samples + 1] = (vim.uv.hrtime() - t0) / 1e6
end
if #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {}) == 0 then
	io.stderr:write("BENCH ERROR leaving insert mode did not draw the file again\n")
	os.exit(2)
end
table.sort(samples)
local p50 = samples[math.ceil(#samples / 2)]

vim.api.nvim_buf_set_lines(0, 0, -1, false, TRACKER)
vim.wo.wrap = true
local wrapped = {}
for i = 1, RUNS do
	collectgarbage("collect")
	vim.api.nvim_buf_set_lines(0, 2, 3, false, { "| lib | todo | | edited " .. i .. " |" })
	local t0 = vim.uv.hrtime()
	vim.api.nvim_feedkeys("i\27", "x", false)
	wrapped[#wrapped + 1] = (vim.uv.hrtime() - t0) / 1e6
end
local drawn = vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true })
if not vim.iter(drawn):any(function(mark)
	return mark[4].virt_text_pos == "overlay"
end) then
	io.stderr:write("BENCH ERROR the wide table was not wrapped\n")
	os.exit(2)
end
table.sort(wrapped)
local table_p50 = wrapped[math.ceil(#wrapped / 2)]

local pass = p50 <= FAIL_THRESHOLD_MS and table_p50 <= FAIL_THRESHOLD_MS
io.stdout:write(
	("BENCH name=markdown lines=%d marks=%d p50=%.2fms threshold=%dms %s\n"):format(#lines, marks, p50, FAIL_THRESHOLD_MS, pass and "PASS" or "FAIL")
)
io.stdout:write(("BENCH name=markdown-wide-table rows=30 p50=%.2fms threshold=%dms\n"):format(table_p50, FAIL_THRESHOLD_MS))
os.exit(pass and 0 or 1)
