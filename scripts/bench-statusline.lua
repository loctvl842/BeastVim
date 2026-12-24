-- =========================================================================
-- Bench: Beast statusline render time, against other statusline plugins
-- =========================================================================
-- Headless benchmark for `lua/beast/libs/statusline`.
--
-- Conforms to the bench contract in docs/development/benchmarking.md:
--   * Run as: nvim --clean --headless -l scripts/bench-statusline.lua
--   * Final stdout line begins with `BENCH ` and includes name=statusline,
--     primary metric, and threshold.
--   * Exit code: 0 PASS, 1 FAIL (threshold), 2 setup error.
--
-- Fairness: every contender is measured the same way, `nvim_eval_statusline`
-- of the plugin's own 'statusline' option string (so the plugin render AND
-- Neovim's parse of its output are both counted), in its own Nvim process
-- (plugins must not see each other), with the same visible content: mode,
-- git branch, diagnostics (4 severities), filetype, cursor position, encoding.
-- Each plugin is configured the way its README shows for those items.
--
-- The other plugins are shallow clones under `.deps/bench-plugins/<name>`
-- (git-ignored). A plugin that is not there, or fails to load, is skipped:
--   mkdir -p .deps/bench-plugins && cd .deps/bench-plugins
--   git clone --depth 1 https://github.com/nvim-lualine/lualine.nvim
--   git clone --depth 1 https://github.com/rebelot/heirline.nvim
--   git clone --depth 1 https://github.com/echasnovski/mini.statusline
--   git clone --depth 1 https://github.com/windwp/windline.nvim
-- =========================================================================

local FAIL_THRESHOLD_US = 1000 -- 1 ms full-bar render
local WARN_THRESHOLD_US = 50 -- soft target - anything slower is suspicious
local RENDERS_PER_RUN = 1000
local RUNS = 9 -- median of this many runs: the median shrugs off a noisy run on a busy machine
local PLUGIN_DIR = ".deps/bench-plugins"
local CONTENDERS = { "lualine", "heirline", "mini.statusline", "windline" }
local DIRS = { lualine = "lualine.nvim", heirline = "heirline.nvim", ["mini.statusline"] = "mini.statusline", windline = "windline.nvim" }

local only = arg and arg[1]

-- =========================================================================
-- Shared setup (same in every process)
-- =========================================================================

vim.opt.runtimepath:prepend(vim.fn.getcwd())
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local target_buf = "lua/beast/libs/statusline/init.lua"
if not pcall(vim.cmd.edit, target_buf) then
	io.stderr:write("BENCH ERROR could not open " .. target_buf .. "\n")
	os.exit(2)
end
vim.go.laststatus = 3
vim.api.nvim_win_set_cursor(0, { 10, 4 })

-- Four severities, so every diagnostics component has something to draw.
local ns = vim.api.nvim_create_namespace("bench-statusline")
local diags = {}
for i = 1, 8 do
	diags[i] = { lnum = i, col = 0, message = "x", severity = (i % 4) + 1 }
end
vim.diagnostic.set(ns, 0, diags)

-- What gitsigns.nvim would publish for the buffer: heirline and windline read the branch from it
-- (lualine and mini.statusline find the branch themselves). Same text Beast shows.
local branch = vim.trim(vim.fn.system({ "git", "branch", "--show-current" }))
vim.b.gitsigns_status_dict = { head = branch }

local function median(xs)
	table.sort(xs)
	return xs[math.ceil(#xs / 2)]
end

---@param fn fun()
---@return number us_per_call
local function measure_fn(fn)
	for _ = 1, 200 do -- warm up
		fn()
	end
	local samples = {}
	for _ = 1, RUNS do
		collectgarbage("collect")
		local t0 = vim.uv.hrtime()
		for _ = 1, RENDERS_PER_RUN do
			fn()
		end
		samples[#samples + 1] = (vim.uv.hrtime() - t0) / 1e3 / RENDERS_PER_RUN
	end
	return median(samples)
end

---@param expr string  a 'statusline' value (usually `%!...` or `%{%...%}`)
---@return number us_per_render
---@return string text
local function measure(expr)
	local opts = { winid = vim.api.nvim_get_current_win() }
	local text = vim.api.nvim_eval_statusline(expr, opts).str
	return measure_fn(function()
		vim.api.nvim_eval_statusline(expr, opts)
	end), text
end

-- =========================================================================
-- Contenders: each returns the 'statusline' string after its own setup
-- =========================================================================

local setups = {}

function setups.lualine()
	require("lualine").setup({
		options = { globalstatus = true, icons_enabled = false },
		sections = {
			lualine_a = { "mode" },
			lualine_b = { "branch" },
			lualine_c = { "diagnostics" },
			lualine_x = { "encoding" },
			lualine_y = { "filetype" },
			lualine_z = { "location" },
		},
		inactive_sections = {},
	})
	-- lualine is event driven: it rebuilds the whole bar on an event (`refresh`, rate limited by its timer)
	-- and stores the result in the 'statusline' option, so a redraw only evaluates a static string.
	-- `_G.bench_update` lets the main loop also time the rebuild, the work Beast does on every redraw.
	_G.bench_update = function()
		require("lualine").refresh({ scope = "window", place = { "statusline" }, force = true, trigger = "autocmd" })
	end
	return vim.o.statusline
end

function setups.heirline()
	local conditions = require("heirline.conditions")
	local mode_names = { n = "NORMAL", i = "INSERT", v = "VISUAL", V = "V-LINE", c = "COMMAND", R = "REPLACE", t = "TERMINAL" }
	local ViMode = {
		init = function(self)
			self.mode = vim.fn.mode(1)
		end,
		provider = function(self)
			return " " .. (mode_names[self.mode:sub(1, 1)] or self.mode) .. " "
		end,
		hl = { bold = true },
		update = { "ModeChanged" },
	}
	local Git = {
		condition = conditions.is_git_repo,
		init = function(self)
			self.head = vim.b.gitsigns_status_dict.head
		end,
		provider = function(self)
			return " " .. self.head .. " "
		end,
	}
	local Diagnostics = {
		condition = conditions.has_diagnostics,
		init = function(self)
			local c = vim.diagnostic.count(0)
			self.errors, self.warns, self.info, self.hints = c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 0
		end,
		update = { "DiagnosticChanged", "BufEnter" },
		{
			provider = function(self)
				return self.errors > 0 and ("E" .. self.errors .. " ")
			end,
			hl = { fg = "red" },
		},
		{
			provider = function(self)
				return self.warns > 0 and ("W" .. self.warns .. " ")
			end,
			hl = { fg = "orange" },
		},
		{
			provider = function(self)
				return self.info > 0 and ("I" .. self.info .. " ")
			end,
			hl = { fg = "cyan" },
		},
		{
			provider = function(self)
				return self.hints > 0 and ("H" .. self.hints .. " ")
			end,
			hl = { fg = "gray" },
		},
	}
	local Encoding = {
		provider = function()
			return " " .. ((vim.bo.fenc ~= "" and vim.bo.fenc) or vim.o.enc):upper() .. " "
		end,
	}
	local Filetype = {
		provider = function()
			return " " .. vim.bo.filetype .. " "
		end,
	}
	require("heirline").setup({
		statusline = { ViMode, Git, Diagnostics, { provider = "%=" }, Encoding, Filetype, { provider = "%l:%c " } },
		opts = { colors = { red = "#ff0000", orange = "#ffa500", cyan = "#00ffff", gray = "#888888" } },
	})
	return vim.o.statusline
end

setups["mini.statusline"] = function()
	require("mini.statusline").setup({ use_icons = false })
	return vim.o.statusline
end

function setups.windline()
	local windline = require("windline")
	local b = require("windline.components.basic")
	local git = require("windline.components.git")
	local state = _G.WindLine.state
	local basic = {}
	basic.divider = { b.divider, "" }
	basic.vi_mode = {
		name = "vi_mode",
		hl_colors = { Normal = { "black", "red" } },
		text = function()
			return { { " " .. state.mode[1] .. " ", state.mode[2] } }
		end,
	}
	basic.git = {
		name = "git",
		hl_colors = { green = { "green", "black" } },
		text = function(bufnr)
			if git.is_git(bufnr) then
				return { { git.git_branch(), "green" } }
			end
			return ""
		end,
	}
	basic.diag = {
		name = "diag",
		hl_colors = { red = { "red", "black" } },
		text = function()
			local c = vim.diagnostic.count(0)
			return { { string.format(" E%d W%d I%d H%d", c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 0), "red" } }
		end,
	}
	basic.right = {
		hl_colors = { gray = { "white", "black" } },
		text = function()
			return {
				{ " ", "gray" },
				{ ((vim.bo.fenc ~= "" and vim.bo.fenc) or vim.o.enc):upper(), "gray" },
				{ " ", "gray" },
				{ b.file_type({ icon = false }), "gray" },
				{ " ", "gray" },
				{ b.line_col, "gray" },
			}
		end,
	}
	windline.setup({
		statuslines = {
			{ filetypes = { "default" }, active = { basic.vi_mode, basic.git, basic.diag, basic.divider, basic.right }, inactive = {} },
		},
	})
	return vim.o.statusline
end

-- =========================================================================
-- Subprocess mode: `-l bench-statusline.lua <plugin>` measures that plugin only
-- =========================================================================

---@param msg any
---@return string
local function oneline(msg)
	return (tostring(msg):gsub("\n.*", ""))
end

if only then
	local setup = setups[only]
	local path = DIRS[only] and (vim.fn.getcwd() .. "/" .. PLUGIN_DIR .. "/" .. DIRS[only])
	if not setup or not path or vim.fn.isdirectory(path) == 0 then
		print(string.format("RESULT %s n/a (not found at %s/%s)", only, PLUGIN_DIR, tostring(DIRS[only])))
		os.exit(0)
	end
	vim.opt.runtimepath:prepend(path)
	vim.cmd("runtime! plugin/**/*.lua plugin/**/*.vim")
	local ok, expr = pcall(setup)
	if not ok then
		print(string.format("RESULT %s n/a (setup failed: %s)", only, oneline(expr)))
		os.exit(0)
	end
	vim.wait(300) -- let async init finish (git branch lookups and the like)
	local okm, us, text = pcall(measure, expr)
	if not okm then
		print(string.format("RESULT %s n/a (render failed: %s)", only, oneline(us)))
		os.exit(0)
	end
	local extra = ""
	if _G.bench_update then
		-- Rebuild + redraw: refresh the bar the way lualine's event handler does, then evaluate it.
		local update_us = measure_fn(function()
			_G.bench_update()
			vim.api.nvim_eval_statusline(vim.o.statusline, { winid = vim.api.nvim_get_current_win() })
		end)
		extra = string.format(" update=%.2f", update_us)
	end
	print(string.format("RESULT %s %.2f%s | %s", only, us, extra, (text:gsub("%s+", " "))))
	os.exit(0)
end

-- =========================================================================
-- Main process: Beast, then each contender in its own Nvim
-- =========================================================================

-- Stand-ins for the globals `beast.setup` publishes: a no-op Log, a palette
-- that resolves every alias; Util and Icon are the real modules.
local noop = function() end
local logger = { trace = noop, debug = noop, info = noop, warn = noop, error = noop }
_G.Log = {
	get = function()
		return logger
	end,
	enabled = function()
		return false
	end,
}
_G.Util = require("beast.util")
_G.Icon = require("beast.icon")
_G.Theme = {
	get = function()
		return setmetatable({}, {
			__index = function()
				return "#ffffff"
			end,
		})
	end,
}

local ok_stl, stl = pcall(require, "beast.libs.statusline")
if not ok_stl then
	io.stderr:write("BENCH ERROR could not load beast.libs.statusline: " .. tostring(stl) .. "\n")
	os.exit(2)
end
local C = require("beast.libs.statusline.components")

local BEAST_EXPR = "%!v:lua.require'beast.libs.statusline'.render()"

---@param name string
---@param layout Beast.Statusline.Config
---@return number us
local function beast(name, layout)
	stl.setup(layout)
	vim.api.nvim_exec_autocmds("BufEnter", {})
	vim.wait(500) -- git_commit fetches asynchronously
	local us, text = measure(BEAST_EXPR)
	print(string.format("%-18s %8.2f us/render   %s", name, us, (text:gsub("%s+", " "))))
	return us
end

print(string.format("Median of %d runs of %d renders, nvim_eval_statusline of the plugin's own 'statusline'.\n", RUNS, RENDERS_PER_RUN))

-- Same visible content as the contenders (mode, branch, diagnostics, filetype, position, encoding).
local beast_us = beast("Beast (equivalent)", {
	left = { C.git_branch, C.diagnostics },
	right = { C.position, C.filetype, C.encoding, C.mode },
})
-- The real config's component set (adds commit blame, shiftwidth, macro, claude, blink, search count, finder).
beast("Beast (full set)", {
	left = { C.git_branch, C.diagnostics, C.finder_lsp },
	right = { C.macro, C.claude, C.blink({ "supermaven" }), C.search_count, C.git_commit, C.position, C.filetype, C.shiftwidth, C.encoding, C.mode },
})

local results = {}
for _, name in ipairs(CONTENDERS) do
	local out = vim.system({ "nvim", "--clean", "--headless", "-l", "scripts/bench-statusline.lua", name }, { text = true }):wait()
	local line = (out.stdout or ""):match("RESULT[^\n]*") or ("RESULT " .. name .. " n/a (no output: " .. oneline(out.stderr or "") .. ")")
	local us, update, text = line:match("^RESULT %S+ ([%d%.]+) update=([%d%.]+) | (.*)$")
	if not us then
		us, text = line:match("^RESULT %S+ ([%d%.]+) | (.*)$")
	end
	if us then
		results[name] = tonumber(update) or tonumber(us)
		local note = update and string.format("redraw only %.2f, rebuild+redraw %.2f", tonumber(us), tonumber(update)) or ""
		print(string.format("%-18s %8.2f us/render   %s   (%.1fx Beast) %s", name, results[name], text, results[name] / beast_us, note))
	else
		print(string.format("%-18s %s", name, (line:gsub("^RESULT %S+ ", ""))))
	end
end

-- =========================================================================
-- Summary line + exit code
-- =========================================================================

local function fmt(name)
	return results[name] and string.format("%.2fus", results[name]) or "n/a"
end
print(
	string.format(
		"BENCH name=statusline beast=%.2fus lualine=%s heirline=%s mini=%s windline=%s threshold=%dus",
		beast_us,
		fmt("lualine"),
		fmt("heirline"),
		fmt("mini.statusline"),
		fmt("windline"),
		FAIL_THRESHOLD_US
	)
)

if beast_us > FAIL_THRESHOLD_US then
	io.stderr:write(string.format("FAIL: %.2f us > %d us threshold\n", beast_us, FAIL_THRESHOLD_US))
	os.exit(1)
end
if beast_us > WARN_THRESHOLD_US then
	io.stderr:write(string.format("WARN: %.2f us > %d us soft target (investigate)\n", beast_us, WARN_THRESHOLD_US))
end
os.exit(0)
