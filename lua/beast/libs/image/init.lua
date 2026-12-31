--- Inline terminal image rendering, drawn over a Neovim window via the
--- terminal's native graphics protocol (iTerm2 OSC 1337 or Kitty graphics).
---
--- Kitty graphics go through `vim.ui.img` (PNG only). Neovim has no iTerm2
--- protocol, so we build that escape ourselves and send it to the host terminal
--- with `nvim_ui_send`. Either way the image is outside Neovim's grid, so the
--- caller must re-`render` after any repaint of the region (resize, full redraw)
--- and `clear` it before tearing the window down.
---
--- Supported on WezTerm/iTerm2 (OSC 1337) and Kitty/Ghostty (Kitty protocol),
--- including inside tmux via DCS passthrough (requires `allow-passthrough on`
--- in tmux.conf). Elsewhere `render` returns false so callers can fall back to
--- a text preview.
local dimensions = require("beast.libs.image.dimensions")
local protocol = require("beast.libs.image.protocol")

local M = {}

-- Base64-ing huge files and pushing them to the TTY is slow; skip anything
-- larger than this by default and let the caller fall back to text.
local DEFAULT_MAX_BYTES = 10 * 1024 * 1024
local DEFAULT_CELL_RATIO = 2.0

---@type table<string, true>
local IMAGE_EXT = {
	png = true,
	jpg = true,
	jpeg = true,
	gif = true,
	webp = true,
	bmp = true,
	tiff = true,
	tif = true,
	ico = true,
	avif = true,
}

---@class Beast.Image.Opts
---@field cell_ratio? number cell height/width fallback when the terminal reports no pixel size (default 2.0)
---@field max_bytes? integer skip files larger than this (default 10MiB)

--- Whether `path` has a known image extension.
---@param path string
---@return boolean
function M.is_image(path)
	local ext = path:match("%.([%w]+)$")
	return ext ~= nil and IMAGE_EXT[ext:lower()] == true
end

--- Which inline-image protocol the host terminal speaks, or nil for none.
---@return Beast.Image.Protocol|nil
function M.protocol()
	return protocol.detect()
end

--- Whether the host terminal understands an inline-image protocol we support.
---@return boolean
function M.supported()
	return protocol.detect() ~= nil
end

--- Write raw bytes to the host terminal, bypassing Neovim's renderer.
--- Wrapped in tmux's DCS passthrough when running under tmux, since tmux
--- otherwise swallows the raw escape sequences instead of forwarding them to
--- the outer terminal.
---@param data string
local function term_write(data)
	if vim.env.TMUX then
		data = protocol.tmux_wrap(data)
	end
	pcall(vim.api.nvim_ui_send, data)
end

--- Where Neovim's pane starts within the real terminal screen (rows of status
--- bar and panes above it, columns of panes to its left), or 0,0 outside tmux.
--- Passthrough cursor-positioning escapes move the *real* terminal's cursor,
--- which knows nothing about tmux's layout, so every absolute row/col computed
--- from Neovim's own (pane-relative) screen must be shifted by this.
---
--- Asked on every draw: panes move without Neovim hearing about it.
---
--- Also how long a passthrough sequence tmux accepts before dropping it, nil
--- outside tmux and on versions that do not say.
---@return integer row_offset, integer col_offset, integer? limit
local function tmux_info()
	if not vim.env.TMUX then
		return 0, 0
	end
	-- Without `-t` tmux answers for the active pane, which need not be ours.
	local cmd = { "tmux", "display-message", "-p" }
	if vim.env.TMUX_PANE then
		vim.list_extend(cmd, { "-t", vim.env.TMUX_PANE })
	end
	cmd[#cmd + 1] = "#{pane_top},#{pane_left},#{status-position},#{status},#{input-buffer-size}"
	local ok, res = pcall(function()
		return vim.system(cmd, { text = true }):wait()
	end)
	if not ok or res.code ~= 0 then
		return 0, 0
	end
	local top, left, position, status, limit = res.stdout:match("(%d+),(%d+),(%a*),(%w*),(%d*)")
	if not top then
		return 0, 0
	end
	-- `pane_top` does not count the status bar. `status` is "off", "on" (one row) or 2 to 5.
	local bar = position == "top" and (status == "on" and 1 or tonumber(status)) or 0
	return tonumber(top) + bar, tonumber(left), tonumber(limit)
end

--- `vim.ui.img` writes with `nvim_ui_send` and offers no say in how, so inside
--- tmux wrap what it sends for the length of `fn`.
---@generic T
---@param fn fun(): T
---@return T
local function with_passthrough(fn)
	if not vim.env.TMUX then
		return fn()
	end
	local send = vim.api.nvim_ui_send
	vim.api.nvim_ui_send = function(data)
		send(protocol.tmux_wrap(data))
	end
	local ok, result = pcall(fn)
	vim.api.nvim_ui_send = send
	if not ok then
		error(result, 0)
	end
	return result
end

--- The last image we drew, so it can be erased exactly. The iTerm2 protocol has
--- no image handle, so the only way to remove an image is to overwrite the cell
--- rectangle it occupies — both when clearing and before drawing a replacement
--- (e.g. on resize), otherwise the old placement leaks behind the new one. The
--- owning window is kept so the erase can be clipped to that window's current
--- bounds and never touch a neighbour (e.g. an explorer opened beside it).
---
--- `key` describes what was asked for; rendering the same again sends nothing.
--- nil once the screen may no longer show it. `id` and `file` are set for a
--- `vim.ui.img` image, which is moved while the file is the same.
---@type { win: integer, row: integer, col: integer, w: integer, h: integer, key: string?, id: integer?, file: string? }?
local last_placement

--- Forget that the image is on screen, so the next `render` draws it again. For
--- callers that know its cells were painted over.
---@param lost? boolean the terminal may not hold the data either (after a screen
--- clear a Kitty terminal has none to move), so send it again
function M.invalidate(lost)
	if last_placement then
		last_placement.key = nil
		if lost then
			last_placement.file = nil
		end
	end
end

--- Whether window `win` overlaps the image on screen, its border included.
---@param win integer
---@return boolean
function M.overlaps(win)
	local p = last_placement
	if not p or not vim.api.nvim_win_is_valid(win) then
		return false
	end
	local info = vim.fn.getwininfo(win)[1]
	-- `winrow`/`wincol` are the outer corner; a border adds a cell on each side.
	local bottom, right = info.winrow + info.winbar + info.height + 2, info.wincol + info.width + 2
	return info.winrow < p.row + p.h and bottom > p.row and info.wincol < p.col + p.w and right > p.col
end

-- A resized terminal is cleared, another tab page was painted over ours, and
-- what happened while the terminal was unfocused (a tmux window switch) is unknown.
vim.api.nvim_create_autocmd({ "VimResized", "TabEnter", "FocusGained" }, {
	group = vim.api.nvim_create_augroup("beast.image", { clear = true }),
	callback = function()
		M.invalidate(true)
	end,
})

-- `vim.ui.img` deletes its images on exit too, but unwrapped, which tmux drops.
-- This runs first: it is registered before `vim.ui.img` is loaded.
vim.api.nvim_create_autocmd("VimLeavePre", {
	group = vim.api.nvim_create_augroup("beast.image.exit", { clear = true }),
	callback = function()
		if last_placement and last_placement.id then
			M.clear()
		end
	end,
})

--- The editor's Normal background as 0xRRGGBB, or nil if unset/transparent.
---@return integer?
local function normal_bg()
	local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = "Normal" })
	if ok and hl and type(hl.bg) == "number" then
		return hl.bg
	end
	return nil
end

--- The screen cells of a window's text area: below the winbar, past the gutter
--- and never beyond the window. nil when it has none on screen.
---@param win integer
---@return { row: integer, col: integer, cols: integer, rows: integer }? area 1-based origin
local function text_area(win)
	if not vim.api.nvim_win_is_valid(win) then
		return nil
	end
	local info = vim.fn.getwininfo(win)[1]
	local rows, cols = info.height, info.width - info.textoff
	-- The first text cell. Unlike `winrow`/`wincol` it is inside a float's border.
	local first = vim.fn.screenpos(win, 1, 1)
	if rows <= 0 or cols <= 0 or first.row == 0 then
		return nil
	end
	return { row = first.row, col = first.col, cols = cols, rows = rows }
end

--- Erase the previously drawn iTerm2 image by overwriting its cells with the
--- editor's Normal background (`vim.ui.img` images are deleted by id instead).
--- The erase is clipped to the owning window's current bounds so a stale
--- full-width placement can't blank a neighbouring window after the layout
--- changed. Clears `last_placement`.
local function erase_last()
	local p = last_placement
	last_placement = nil
	if not p then
		return
	end
	-- Clip the placement to the window's current text area; cells outside it now
	-- belong to something else (already repainted by Neovim) and must not be
	-- touched. A closed window leaves the whole placement to erase.
	local top, left, right, bottom = p.row, p.col, p.col + p.w, p.row + p.h
	if vim.api.nvim_win_is_valid(p.win) then
		local area = text_area(p.win)
		if not area then
			return
		end
		top = math.max(top, area.row)
		left = math.max(left, area.col)
		right = math.min(right, area.col + area.cols)
		bottom = math.min(bottom, area.row + area.rows)
	end
	if right > left and bottom > top then
		local row_off, col_off = tmux_info()
		term_write(protocol.erase_rect_seq(top + row_off, left + col_off, right - left, bottom - top, normal_bg()))
	end
end

--- Delete the `vim.ui.img` image `id`.
---@param id integer
local function delete_image(id)
	pcall(with_passthrough, function()
		return vim.ui.img.del(id)
	end)
end

--- Show `bytes` through `vim.ui.img`, moving the current image when it is the same file.
---@param bytes string
---@param file string what `bytes` came from, changes with the content
---@param rect vim.ui.img.Opts
---@return integer? id nil when it could not be shown
local function show_image(bytes, file, rect)
	local last = last_placement
	local ok, id = pcall(with_passthrough, function()
		if last and last.id and last.file == file then
			return vim.ui.img.set(last.id, rect)
		end
		return vim.ui.img.set(bytes, rect)
	end)
	-- The new one is up before the old one goes, so switching files does not blink.
	if last and last.id and last.id ~= (ok and id or nil) then
		delete_image(last.id)
	end
	return ok and id or nil
end

--- Render `path` as an inline image, fitted and centred inside the content area
--- of `win`, using whichever protocol the terminal supports.
--- Returns false (so the caller can fall back to text) when the terminal is
--- unsupported or the file is missing / empty / too large / wrong format, with a
--- reason when there is something the user can do about it.
---@param win integer
---@param path string
---@param opts? Beast.Image.Opts
---@return boolean ok
---@return string? reason
function M.render(win, path, opts)
	opts = opts or {}
	-- Kept past this call for the erase, where 0 would mean another window.
	win = win == 0 and vim.api.nvim_get_current_win() or win
	local proto = protocol.detect()
	if not proto or not vim.api.nvim_win_is_valid(win) then
		return false
	end

	-- The Kitty direct path only carries PNG; non-PNG would need conversion
	-- (deliberately out of scope to stay dependency-free).
	if proto == "kitty" and not M.is_image(path) then
		return false
	end

	local max_bytes = opts.max_bytes or DEFAULT_MAX_BYTES
	local stat = vim.uv.fs_stat(path)
	if not stat or stat.type ~= "file" or stat.size == 0 or stat.size > max_bytes then
		M.clear()
		return false
	end

	local area = text_area(win)
	if not area then
		-- No room to show it: not a failure, it returns when the window grows.
		M.clear()
		return true
	end
	local row_off, col_off, limit = tmux_info()
	local file = table.concat({ path, stat.mtime.sec, stat.mtime.nsec, stat.size }, "\0")
	local key = table.concat({ file, win, area.row, area.col, area.cols, area.rows, row_off, col_off }, "\0")
	if last_placement and last_placement.key == key then
		return true
	end

	local f = io.open(path, "rb")
	if not f then
		return false
	end
	local bytes = f:read("*a")
	f:close()
	if not bytes or #bytes == 0 then
		return false
	end

	-- Kitty's direct transmission expects PNG bytes; bail to text otherwise.
	if proto == "kitty" and not protocol.is_png(bytes) then
		-- The previous image must not stay over the caller's fallback text.
		M.clear()
		return false
	end

	local row, col, cols, rows = area.row, area.col, area.cols, area.rows

	-- Fit the image inside the cols x rows box preserving aspect ratio, then
	-- centre it. Both protocols take an explicit cell size, so we compute the
	-- contained box ourselves — guaranteeing it never spills past the window
	-- edge, and stays centred regardless of shape.
	local img_w, img_h = dimensions.size(bytes)
	local draw_w, draw_h = cols, rows
	if img_w and img_h and img_w > 0 and img_h > 0 then
		local ratio = dimensions.cell_aspect(opts.cell_ratio or DEFAULT_CELL_RATIO)
		draw_w, draw_h = dimensions.fit_cells(img_w, img_h, cols, rows, ratio)
	end
	local draw_row = row + math.floor((rows - draw_h) / 2)
	local draw_col = col + math.floor((cols - draw_w) / 2)

	local placement = { win = win, row = draw_row, col = draw_col, w = draw_w, h = draw_h, key = key }
	if proto == "kitty" then
		local rect = { row = draw_row + row_off, col = draw_col + col_off, width = draw_w, height = draw_h }
		placement.id = show_image(bytes, file, rect)
		if not placement.id then
			last_placement = nil
			return false
		end
		placement.file = file
	else
		-- Erase any previous placement first, or it leaks behind the new image
		-- (e.g. when re-rendering at a new position after a window resize).
		erase_last()
		local data = protocol.at_cursor(draw_row + row_off, draw_col + col_off, protocol.iterm_seq(bytes, draw_w, draw_h))
		if limit and #protocol.tmux_wrap(data) > limit then
			return false, "image too large for tmux: raise input-buffer-size"
		end
		term_write(data)
	end
	last_placement = placement
	return true
end

--- Erase the inline image previously drawn by `render`. A `vim.ui.img` image is
--- deleted by id; iTerm2 images (which have no handle and sit in terminal cells
--- that Neovim's grid diff won't repaint over) are removed by overwriting the
--- exact rectangle they occupy with the editor's Normal background, so the
--- cleared region blends in instead of leaving a mismatched (grey) block.
function M.clear()
	local p = last_placement
	if p and p.id then
		last_placement = nil
		delete_image(p.id)
	else
		erase_last()
	end
end

return M
