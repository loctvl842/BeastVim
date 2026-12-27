-- =========================================================================
-- Bench: Beast statuscolumn render time
-- =========================================================================
-- Headless benchmark for `lua/beast/libs/statuscolumn`.
--
-- Conforms to the bench contract in `docs/tec-config/health-config.md`:
--   * Run as: nvim --clean --headless -l scripts/bench-statuscolumn.lua
--   * Final stdout line begins with `BENCH ` and includes name=statuscolumn,
--     primary metric, and threshold.
--   * Exit code: 0 PASS, 1 FAIL (threshold), 2 setup error.
--
-- Every measurement is a whole redraw: the window state is dropped, then each row is rendered once, as
-- Neovim does. Rendering the same row twice within one redraw never happens in the editor.
-- =========================================================================

local FAIL_THRESHOLD_US = 5 -- per line
local LINES = 5000
local RUNS = 5
local REDRAWS = 50

vim.opt.runtimepath:prepend(vim.fn.getcwd())
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path
_G.Util = require("beast.util")

local ok_stc, stc = pcall(require, "beast.libs.statuscolumn")
if not ok_stc then
	io.stderr:write("BENCH ERROR could not load beast.libs.statuscolumn: " .. tostring(stc) .. "\n")
	os.exit(2)
end
local cache = require("beast.libs.statuscolumn.cache")

local buf = vim.api.nvim_create_buf(false, true)
local lines = {}
for i = 1, LINES do
	lines[i] = string.format("line %d - some content here", i)
end
vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
-- the lib renders nothing for a "nofile" buffer, so the scratch buffer must pass as a normal one
vim.bo[buf].buftype = ""
vim.api.nvim_win_set_buf(0, buf)
local winid = vim.api.nvim_get_current_win()

stc.setup({})
vim.wo.number = true
-- without a first redraw display_tick is 0, which the lib reads as "no tick": rebuild on every row
vim.cmd("redraw")

local function eval_line(lnum)
	return vim.api.nvim_eval_statusline(vim.go.statuscolumn, { winid = winid, use_statuscol_lnum = lnum }).str
end

if eval_line(1) == "" then
	io.stderr:write("BENCH ERROR the statuscolumn renders nothing, the numbers would mean nothing\n")
	os.exit(2)
end

--- Median time of one redraw of `rows` rows, in µs.
---@param rows integer
---@return number
local function redraw_us(rows)
	local samples = {}
	for _ = 1, RUNS do
		collectgarbage("collect")
		local t0 = vim.uv.hrtime()
		for _ = 1, REDRAWS do
			cache.drop_win(winid)
			for lnum = 1, rows do
				eval_line(lnum)
			end
		end
		samples[#samples + 1] = (vim.uv.hrtime() - t0) / 1e3 / REDRAWS
	end
	table.sort(samples)
	return samples[math.ceil(#samples / 2)]
end

--- Sign extmarks, shaped like the real ones, until the buffer holds `count`.
local seeded = 0
local diag_ns = vim.api.nvim_create_namespace("nvim.bench.diagnostic.signs")
local git_ns = vim.api.nvim_create_namespace("beast_git_signs_unstaged")
local function seed_signs(count)
	for i = seeded + 1, count do
		local diagnostic = i % 3 == 0
		vim.api.nvim_buf_set_extmark(buf, diagnostic and diag_ns or git_ns, i - 1, 0, {
			sign_text = diagnostic and "E " or "•",
			sign_hl_group = diagnostic and "DiagnosticSignError" or "BeastGitAdd",
			priority = diagnostic and 20 or 6,
		})
	end
	seeded = count
end

local bare45 = redraw_us(45)
seed_signs(30)
local redraw45 = redraw_us(45)
local redraw200 = redraw_us(200)
seed_signs(LINES)
local many45 = redraw_us(45)

print(string.format("45 rows, no signs      %8.1f µs/redraw", bare45))
print(string.format("45 rows, 30 signs      %8.1f µs/redraw", redraw45))
print(string.format("200 rows, 30 signs     %8.1f µs/redraw", redraw200))
print(string.format("45 rows, %d signs    %8.1f µs/redraw", LINES, many45))

local line_us = redraw200 / 200
print(
	string.format(
		"BENCH name=statuscolumn line=%.3fus bare45=%.1fus redraw45=%.1fus redraw200=%.1fus signs%d_45=%.1fus threshold=%dus",
		line_us,
		bare45,
		redraw45,
		redraw200,
		LINES,
		many45,
		FAIL_THRESHOLD_US
	)
)

if line_us > FAIL_THRESHOLD_US then
	io.stderr:write(string.format("FAIL: %.3f µs/line > %d µs threshold\n", line_us, FAIL_THRESHOLD_US))
	os.exit(1)
end
os.exit(0)
