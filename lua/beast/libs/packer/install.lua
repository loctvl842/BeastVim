--- The first-start install page: a logo that fills from the middle with the overall `vim.pack` percent.
local View = require("beast.libs.view")
local config = require("beast.libs.packer.config")
local ease = require("beast.libs.packer.ease")
local logo = require("beast.libs.packer.logo")

local log = Log.get("packer")

local M = {}

local CAPTION = "Installing plugins"
local DONE_CAPTION = "Plugins installed"
local WISH = "May your startup be fast and your bugs be few."
local HINT = "Press Enter to continue"
local TICK_MS = 30
local FINISH_MAX_MS = 5000

---@class Beast.Packer.Install.Page
---@field logos Beast.Packer.Logo[] every usable drawing
---@field logo? Beast.Packer.Logo the one that fits the terminal now
---@field shown number percent on screen (eased)
---@field main Beast.View.Instance
---@field ns integer
---@field timer? uv.uv_timer_t
---@field width integer content width of the window
---@field top integer 0-based line of the first row of the drawing
---@field pad integer bytes of indent in front of every drawing row
---@field pct_line integer 0-based
---@field cap_line integer 0-based; the wish is two lines below, the hint three
---@field ready boolean the install is done and the page waits for Enter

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

--- Write the fixed lines for the drawing that fits now: the window covers the screen (above the command
--- line) and the content is centered inside it, so the page is just the logo floating on the editor background.
---@param p Beast.Packer.Install.Page
local function layout(p)
	local lg = p.logo
	local width = vim.o.columns
	local height = vim.o.lines - vim.o.cmdheight
	local block = lg and lg.height + 8 or 7 -- 1 above the drawing; percent, caption, wish and hint below
	local lines = {}
	local function blank(count)
		for _ = 1, count do
			table.insert(lines, "")
		end
	end
	blank(math.max(0, math.floor((height - block) / 2)))
	if lg then
		blank(1)
		p.top = #lines
		p.pad = math.max(0, math.floor((width - lg.width) / 2))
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
	blank(height - #lines) -- the rest of the screen
	p.width = width

	local buf = p.main.buf --[[@as integer]]
	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].modifiable = false
	vim.api.nvim_win_set_config(p.main.win --[[@as integer]], {
		relative = "editor",
		width = width,
		height = height,
		row = 0,
		col = 0,
	})
end

--- Draw the percent and mark every ink cell: the nearest `lit_count` get the fill color, the rest the dim one.
---@param p Beast.Packer.Install.Page
local function render(p)
	local buf = p.main.buf --[[@as integer]]
	local text, pad = centered(string.format("%d%%", math.floor(p.shown + 0.5)), p.width)
	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, p.pct_line, p.pct_line + 1, false, { text })
	vim.api.nvim_buf_clear_namespace(buf, p.ns, 0, -1)
	vim.api.nvim_buf_set_extmark(buf, p.ns, p.pct_line, pad, { end_col = #text, hl_group = "BeastPackerProgress" })
	local caption = p.ready and DONE_CAPTION or CAPTION
	local cap_line, cap_pad = centered(caption, p.width)
	vim.api.nvim_buf_set_lines(buf, p.cap_line, p.cap_line + 1, false, { cap_line })
	vim.api.nvim_buf_set_extmark(buf, p.ns, p.cap_line, cap_pad, { end_col = cap_pad + #caption, hl_group = "BeastPackerComment" })
	if p.ready then
		local wish_line, wish_pad = centered(WISH, p.width)
		local hint_line, hint_pad = centered(HINT, p.width)
		vim.api.nvim_buf_set_lines(buf, p.cap_line + 2, p.cap_line + 4, false, { wish_line, hint_line })
		vim.api.nvim_buf_set_extmark(buf, p.ns, p.cap_line + 2, wish_pad, { end_col = wish_pad + #WISH, hl_group = "BeastPackerTitle" })
		vim.api.nvim_buf_set_extmark(buf, p.ns, p.cap_line + 3, hint_pad, { end_col = hint_pad + #HINT, hl_group = "BeastPackerComment" })
	end
	vim.bo[buf].modifiable = false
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
	page = nil
end

--- True when a person is looking at this Neovim (a UI is attached).
---@return boolean
function M.interactive()
	return #vim.api.nvim_list_uis() > 0
end

--- Block until Enter. Keys typed during the install are dropped first, so they cannot skip the prompt.
--- It polls with `vim.wait` (not a blocking `getcharstr`) so a resize still runs `VimResized` and the page redraws.
function M.wait_enter()
	while vim.fn.getchar(1) ~= 0 do
		vim.fn.getchar()
	end
	local size = { vim.o.columns, vim.o.lines }
	while true do
		vim.wait(TICK_MS)
		if size[1] ~= vim.o.columns or size[2] ~= vim.o.lines then
			size = { vim.o.columns, vim.o.lines }
			M.refit()
		end
		if vim.fn.getchar(1) ~= 0 then
			local ok, key = pcall(vim.fn.getcharstr)
			if not ok or key == "\r" or key == "\n" then
				return
			end
		end
	end
end

--- Let the page catch up with 100% (the sweep, at most 5 seconds), show the wish and wait for Enter, then close.
--- It drives the ticks itself instead of relying on the timer, so the wait is deterministic.
--- Without a UI (headless) there is nobody to press Enter, so it closes right after the sweep.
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
	if M.interactive() then
		page.shown = 100
		page.ready = true
		render(page)
		vim.cmd("redraw")
		M.wait_enter()
	end
	M.close()
end

--- Re-pick the drawing for the current screen size and repaint the page.
function M.refit()
	if not page then
		return
	end
	page.logo = M.choose(page.logos)
	layout(page)
	render(page)
	vim.cmd("redraw!") -- a resize clears the screen: repaint everything, also while a wait loop owns the editor
end

--- Open the page: a borderless full-screen window with the editor's own background and the content centered in it. Safe to call twice.
function M.open()
	if page then
		return
	end
	-- The packer highlights are applied at the end of setup(), after the install: this page opens before.
	require("beast").apply_highlights("beast.libs.packer.highlights")
	target = 0

	local main_buf = View.buf.new("beast-packer-install")
	local main_win = vim.api.nvim_open_win(main_buf, false, {
		relative = "editor",
		row = 0,
		col = 0,
		width = 1,
		height = 1,
		style = "minimal",
		focusable = false,
		zindex = 101,
	})
	View.win.wo(main_win, "wrap", false)
	View.win.wo(main_win, "winhighlight", "Normal:Normal")

	local logos = M.load_logos()
	page = {
		logos = logos,
		logo = M.choose(logos),
		shown = 0,
		main = View(main_buf, main_win),
		ns = vim.api.nvim_create_namespace("beast_packer_install"),
		width = 0,
		top = 0,
		pad = 0,
		pct_line = 0,
		cap_line = 0,
		ready = false,
	}
	layout(page)
	render(page)
	vim.api.nvim_create_autocmd("VimResized", {
		group = vim.api.nvim_create_augroup("BeastPackerInstall", { clear = true }),
		callback = M.refit,
	})
	vim.cmd("redraw")
end

return M
