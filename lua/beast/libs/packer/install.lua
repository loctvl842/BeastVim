--- The first-start install page: a logo that fills from the middle with the overall `vim.pack` percent.
local View = require("beast.libs.view")
local config = require("beast.libs.packer.config")
local ease = require("beast.libs.packer.ease")
local logo = require("beast.libs.packer.logo")

local log = Log.get("packer")

local M = {}

local CAPTION = "Installing plugins"
local TICK_MS = 30
local FINISH_MAX_MS = 5000

---@class Beast.Packer.Install.Page
---@field logos Beast.Packer.Logo[] every usable drawing
---@field logo? Beast.Packer.Logo the one that fits the terminal now
---@field shown number percent on screen (eased)
---@field main Beast.View.Instance
---@field backdrop Beast.View.Instance
---@field ns integer
---@field timer? uv.uv_timer_t
---@field width integer content width of the window
---@field top integer 0-based line of the first row of the drawing
---@field pad integer bytes of indent in front of every drawing row
---@field pct_line integer 0-based
---@field cap_line integer 0-based

---@type Beast.Packer.Install.Page?
local page
local target = 0 -- real percent from vim.pack; kept while no page is open, reset by open()

---@type table<string, true> paths already reported, so a bad file is logged once
local reported = {}

---@param path string
---@param err string
local function skip(path, err)
	if not reported[path] then
		reported[path] = true
		log.warn("logo unusable", { path = path, err = err })
	end
end

--- Read and parse the drawings named by `install.logos` (paths on the runtimepath).
--- A missing, unreadable or invalid file is skipped and logged once: it only means no logo, never a failed install.
---@return Beast.Packer.Logo[]
function M.load_logos()
	local logos = {}
	for _, path in ipairs(config.install.logos or {}) do
		local file = vim.api.nvim_get_runtime_file(path, false)[1]
		local text = file and io.open(file, "r")
		local body = text and text:read("*a")
		if text then
			text:close()
		end
		if not file then
			skip(path, "not found on the runtimepath")
		elseif not body then
			skip(path, "cannot read the file")
		else
			local parsed, err = logo.parse(body)
			if parsed then
				table.insert(logos, parsed)
			else
				skip(path, err)
			end
		end
	end
	return logos
end

--- The drawing that fits the terminal now, or nil.
---@param logos Beast.Packer.Logo[]
---@return Beast.Packer.Logo?
function M.choose(logos)
	return logo.pick(logos, vim.o.columns, vim.o.lines)
end

---@param text string
---@param width integer
---@return string line
---@return integer pad
local function centered(text, width)
	local pad = math.max(0, math.floor((width - vim.fn.strdisplaywidth(text)) / 2))
	return string.rep(" ", pad) .. text, pad
end

--- Write the fixed lines, size and center the window for the drawing that fits now.
---@param p Beast.Packer.Install.Page
local function layout(p)
	local lg = p.logo
	local width = lg and lg.width + 16 or 30
	local height = lg and lg.height + 10 or 5
	local lines = {}
	local function blank(count)
		for _ = 1, count do
			table.insert(lines, "")
		end
	end
	if lg then
		blank(3)
		p.top = #lines
		p.pad = math.floor((width - lg.width) / 2)
		for _, row in ipairs(lg.rows) do
			table.insert(lines, string.rep(" ", p.pad) .. row)
		end
		blank(1)
	else
		blank(1)
	end
	p.pct_line = #lines
	blank(2)
	p.cap_line = #lines
	table.insert(lines, (centered(CAPTION, width)))
	blank(lg and 3 or 1)
	p.width = width

	local buf = p.main.buf --[[@as integer]]
	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].modifiable = false
	vim.api.nvim_win_set_config(p.main.win --[[@as integer]], {
		relative = "editor",
		width = width,
		height = height,
		row = math.floor((vim.o.lines - height - 2) / 2),
		col = math.floor((vim.o.columns - width - 2) / 2),
	})
	vim.api.nvim_win_set_config(p.backdrop.win --[[@as integer]], {
		relative = "editor",
		row = 0,
		col = 0,
		width = vim.o.columns,
		height = vim.o.lines,
	})
end

--- Draw the percent and mark every ink cell: the nearest `lit_count` get the fill color, the rest the dim one.
---@param p Beast.Packer.Install.Page
local function render(p)
	local buf = p.main.buf --[[@as integer]]
	local text, pad = centered(string.format("%d%%", math.floor(p.shown + 0.5)), p.width)
	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, p.pct_line, p.pct_line + 1, false, { text })
	vim.bo[buf].modifiable = false

	vim.api.nvim_buf_clear_namespace(buf, p.ns, 0, -1)
	vim.api.nvim_buf_set_extmark(buf, p.ns, p.pct_line, pad, { end_col = #text, hl_group = "BeastPackerProgress" })
	local _, cap_pad = centered(CAPTION, p.width)
	vim.api.nvim_buf_set_extmark(buf, p.ns, p.cap_line, cap_pad, { end_col = cap_pad + #CAPTION, hl_group = "BeastPackerComment" })
	local lg = p.logo
	if not lg then
		return
	end
	local lit = logo.lit_count(lg, p.shown)
	for i, cell in ipairs(logo.order(lg)) do
		local col = p.pad + cell.byte
		vim.api.nvim_buf_set_extmark(buf, p.ns, p.top + cell.row - 1, col, {
			end_col = col + cell.len,
			hl_group = i <= lit and "BeastPackerLogoFill" or "BeastPackerLogoDim",
		})
	end
end

local function stop_timer()
	if page and page.timer then
		page.timer:stop()
		page.timer:close()
		page.timer = nil
	end
end

--- One step of the page: ease toward the real percent and repaint.
function M.tick()
	if not page then
		return
	end
	page.shown = ease.step(page.shown, target, config.install_smoothing())
	render(page)
	vim.cmd("redraw")
end

--- Keep ticking every 30 ms until the page has caught up with the real percent.
local function ensure_timer()
	if not page or page.timer then
		return
	end
	local timer = assert(vim.uv.new_timer())
	page.timer = timer
	timer:start(
		TICK_MS,
		TICK_MS,
		vim.schedule_wrap(function()
			if not page or page.timer ~= timer then
				return
			end
			M.tick()
			if page and page.shown >= target then
				stop_timer()
			end
		end)
	)
end

---@return boolean
function M.is_open()
	return page ~= nil
end

--- Percent currently on screen, or nil without a page.
---@return number?
function M.shown()
	return page and page.shown
end

--- The real percent from vim.pack. Kept even when no page is open; `open` starts from 0 again.
---@param percent number
function M.set_target(percent)
	target = percent
	ensure_timer()
end

--- True while Neovim is still starting: an install now is the first-start install.
---@return boolean
function M.is_startup()
	return vim.v.vim_did_enter == 0
end

function M.close()
	if not page then
		return
	end
	stop_timer()
	pcall(vim.api.nvim_del_augroup_by_name, "BeastPackerInstall")
	page.main:close()
	page.backdrop:close()
	page = nil
end

--- Let the page catch up with 100% (the sweep), then close it. Waits at most 5 seconds.
--- It drives the ticks itself instead of relying on the timer, so the wait is deterministic.
function M.finish()
	if not page then
		return
	end
	M.set_target(100)
	stop_timer()
	local deadline = vim.uv.hrtime() + FINISH_MAX_MS * 1e6
	while page.shown < 100 and vim.uv.hrtime() < deadline do
		M.tick()
		vim.wait(TICK_MS)
	end
	M.close()
end

local function on_resize()
	if not page then
		return
	end
	page.logo = M.choose(page.logos)
	layout(page)
	render(page)
	vim.cmd("redraw")
end

--- Open the page: a dimmed backdrop and a window sized to the logo, centered. Safe to call twice.
function M.open()
	if page then
		return
	end
	-- The packer highlights are applied at the end of setup(), after the install: this page opens before.
	require("beast").apply_highlights("beast.libs.packer.highlights")
	target = 0

	local backdrop_buf = View.buf.new("beast-backdrop")
	local backdrop_win = vim.api.nvim_open_win(backdrop_buf, false, {
		relative = "editor",
		row = 0,
		col = 0,
		width = vim.o.columns,
		height = vim.o.lines,
		style = "minimal",
		focusable = false,
		zindex = 100,
	})
	View.win.wo(backdrop_win, "winblend", config.ui.backdrop)
	View.win.wo(backdrop_win, "winhighlight", "Normal:BeastPackerBackdrop")

	local main_buf = View.buf.new("beast-packer-install")
	local main_win = vim.api.nvim_open_win(main_buf, false, {
		relative = "editor",
		row = 0,
		col = 0,
		width = 1,
		height = 1,
		style = "minimal",
		border = "rounded",
		focusable = false,
		zindex = 101,
	})
	View.win.wo(main_win, "wrap", false)
	View.win.wo(main_win, "winhighlight", "Normal:BeastPackerNormal,FloatBorder:BeastPackerBorder")

	local logos = M.load_logos()
	page = {
		logos = logos,
		logo = M.choose(logos),
		shown = 0,
		main = View(main_buf, main_win),
		backdrop = View(backdrop_buf, backdrop_win),
		ns = vim.api.nvim_create_namespace("beast_packer_install"),
		width = 0,
		top = 0,
		pad = 0,
		pct_line = 0,
		cap_line = 0,
	}
	layout(page)
	render(page)
	vim.api.nvim_create_autocmd("VimResized", {
		group = vim.api.nvim_create_augroup("BeastPackerInstall", { clear = true }),
		callback = on_resize,
	})
	vim.cmd("redraw")
end

return M
