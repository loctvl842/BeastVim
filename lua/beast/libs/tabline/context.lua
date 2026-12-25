local buffers_mod = require("beast.libs.tabline.buffers")
local config = require("beast.libs.tabline.config")
local icons_mod = require("beast.libs.tabline.icons")
local name_mod = require("beast.libs.tabline.name")
local truncate = require("beast.libs.tabline.truncate")

local ok_devicons, devicons = pcall(require, "nvim-web-devicons")

--- Custom icons for buffers that nvim-web-devicons doesn't know about
--- (URI-style names like `health://`). Registered once on module load so
--- the side-effect stays scoped to the tabline lib.
---@type table<string, { icon: string, color: string, cterm_color: string, name: string }>
local custom_icons = {
	checkhealth = {
		icon = "󰓙",
		color = "#a3be8c",
		cterm_color = "108",
		name = "Checkhealth",
	},
}

if ok_devicons then
	if devicons.set_icon_by_filetype then
		local ft_map = {}
		for ft in pairs(custom_icons) do
			ft_map[ft] = ft
		end
		devicons.set_icon_by_filetype(ft_map)
	end
	if devicons.set_icon then
		devicons.set_icon(custom_icons)
	end
end

local M = {}

--- Entries kept by the icon cache before it starts again from empty.
M.icon_cache_max = 256

--- Icon lookups, by full name and filetype (the only inputs of the lookup). A lookup costs
--- about 13 us per buffer and the answer practically never changes between two rebuilds.
---@type table<string, Beast.Tabline.IconInfo>
local icon_cache = {}
local icon_cache_size = 0
local icon_cache_generation = -1

--- Forget every cached icon (the colors depend on the colorscheme and 'background').
function M.clear_icon_cache()
	icon_cache = {}
	icon_cache_size = 0
end

---@class Beast.Tabline.DiagSummary
---@field severity integer Highest severity present (1=ERROR … 4=HINT)
---@field count integer Total diagnostics on this buffer
---@field errors table<integer, integer> Per-severity counts

--- Build a diag_by_buf table for the listed buffers from the diagnostic counts (buffers without
--- diagnostics get no entry). Counting per listed buffer scales with the bar, where walking every
--- diagnostic of every buffer scales with the whole workspace.
---@param listed integer[]
---@return table<integer, Beast.Tabline.DiagSummary>
local function build_diag_by_buf(listed)
	local by_buf = {}
	for _, bufnr in ipairs(listed) do
		local errors = vim.diagnostic.count(bufnr)
		if next(errors) then
			local severity, count = vim.diagnostic.severity.HINT, 0
			for sev, n in pairs(errors) do
				count = count + n
				severity = math.min(severity, sev)
			end
			by_buf[bufnr] = { severity = severity, count = count, errors = errors }
		end
	end
	return by_buf
end

---@class Beast.Tabline.IconInfo
---@field icon string
---@field color? string
---@field width integer Display width of the icon

---@class Beast.Tabline.Context
---@field columns integer
---@field current_buf integer
---@field effective_active integer Active buffer for highlighting (-1 when sidebar focused)
---@field anchor_bufnr? integer Best buffer for truncation anchor (last active, even during sidebar focus)
---@field visible_bufs table<integer, boolean> Buffers currently visible in any window
---@field sidebar_winid? integer
---@field sidebar_width? integer
---@field sidebar_title? string
---@field listed_buffers integer[]
---@field names_by_buf table<integer, string>
---@field icons_by_buf table<integer, Beast.Tabline.IconInfo>
---@field modified_by_buf table<integer, boolean>
---@field diag_by_buf table<integer, Beast.Tabline.DiagSummary>
---@field tabpages integer[]
---@field current_tabnr integer
---@field tabpages_width integer
---@field toggle_button_width integer
---@field visibility_width integer
---@field pid_width integer Display width reserved for PID badge (0 when show_pid is off)
---@field buttons_compact boolean Icon-only right-side buttons (no label) when the buffer list would overflow
---@field edge_trim_bufs? table<integer, boolean> Buffers rendered with edge trimming (skip min_cell_width)
---@field edge_trim_compact? table<integer, string> Map of buffer → pull side ("left"|"right") for compact edge trim

--- Build the render context. Called once per render.
---@param state table Module-level state from init.lua
---@return Beast.Tabline.Context
function M.build(state)
	local listed = buffers_mod.list()

	-- Fetch all buffer names once (shared by name disambiguation + icon lookup)
	local raw_names = {}
	for _, bufnr in ipairs(listed) do
		raw_names[bufnr] = vim.api.nvim_buf_get_name(bufnr)
	end

	local names = name_mod.build_names(listed, raw_names)

	-- Pre-compute icon data for all buffers
	local icons_by_buf = {}
	if ok_devicons then
		if icon_cache_generation ~= icons_mod._generation or icon_cache_size > M.icon_cache_max then
			icon_cache_generation = icons_mod._generation
			M.clear_icon_cache()
		end
		for _, bufnr in ipairs(listed) do
			local fullname = raw_names[bufnr]
			local ft = vim.api.nvim_get_option_value("filetype", { buf = bufnr })
			local key = fullname .. "\0" .. ft
			local info = icon_cache[key]
			if not info then
				local filename = vim.fs.basename(fullname)
				local ext = filename:match("%.([^%.]+)$") or ""
				local icon, color
				if filename ~= "" then
					icon, color = devicons.get_icon_color(filename, ext, { default = false })
				end
				if not icon and ft ~= "" and devicons.get_icon_color_by_filetype then
					icon, color = devicons.get_icon_color_by_filetype(ft, { default = false })
				end
				if not icon then
					icon, color = devicons.get_icon_color(filename, ext, { default = true })
				end
				icon = icon or ""
				info = { icon = icon, color = color, width = truncate.displaywidth(icon) }
				icon_cache[key] = info
				icon_cache_size = icon_cache_size + 1
			end
			icons_by_buf[bufnr] = info
		end
	end

	-- Pre-compute modified state for all buffers
	local modified_by_buf = {}
	for _, bufnr in ipairs(listed) do
		modified_by_buf[bufnr] = vim.api.nvim_get_option_value("modified", { buf = bufnr })
	end

	-- Resolve effective active buffer
	-- When focus is on a sidebar, no buffer is "selected" — all show as visible/normal
	-- When focus is on a non-listed buffer (finder, floating UI), preserve last active as selected
	local current_buf = vim.api.nvim_get_current_buf()
	local effective = current_buf
	local anchor_bufnr = current_buf
	if buffers_mod.is_sidebar_buf(current_buf) then
		effective = -1
		anchor_bufnr = state.last_active_bufnr
	elseif not vim.bo[current_buf].buflisted then
		effective = state.last_active_bufnr or current_buf
		anchor_bufnr = state.last_active_bufnr or current_buf
	end

	-- Sidebar detection: check first window of tabpage
	local sidebar_winid, sidebar_width, sidebar_title
	local wins = vim.api.nvim_tabpage_list_wins(0)
	if wins[1] then
		local first_buf = vim.api.nvim_win_get_buf(wins[1])
		local title = buffers_mod.sidebar_title(first_buf)
		if title ~= nil then
			sidebar_winid = wins[1]
			sidebar_width = vim.api.nvim_win_get_width(wins[1])
			sidebar_title = title
		end
	end

	-- Build set of buffers visible in any window of this tabpage
	local visible_bufs = {}
	for _, w in ipairs(wins) do
		visible_bufs[vim.api.nvim_win_get_buf(w)] = true
	end

	-- Diagnostics: counted again only when they changed (DiagnosticChanged marks `diag_dirty`) or
	-- when the listed buffers did; every other rebuild (BufEnter, WinResized, ...) reuses the last
	-- counts. In insert mode with 'update_in_insert' off the last counts stay on screen (the badge
	-- must not change while typing); `diag_dirty` stays set, so the next rebuild after Insert counts.
	local diag_key = table.concat(listed, ",")
	if state.diag_dirty ~= false or state.last_diag_key ~= diag_key or not state.last_diag_by_buf then
		local frozen = state.last_diag_by_buf ~= nil
			and vim.api.nvim_get_mode().mode:find("^[iR]") ~= nil
			and (vim.diagnostic.config() or {}).update_in_insert == false
		if not frozen then
			state.last_diag_by_buf = build_diag_by_buf(listed)
			state.last_diag_key = diag_key
			state.diag_dirty = false
		end
	end
	local diag_by_buf = state.last_diag_by_buf

	-- Tabpages
	local tabpages = vim.api.nvim_list_tabpages()
	local current_tabnr = vim.api.nvim_get_current_tabpage()

	-- Exact tabpages width (computed in context so buffer_list can use it)
	local tabpages_width = 0
	if #tabpages >= 2 then
		for _, tp in ipairs(tabpages) do
			local tabnr = vim.api.nvim_tabpage_get_number(tp)
			-- Each tab renders as " <n> " = len(n) + 2 spaces
			tabpages_width = tabpages_width + #tostring(tabnr) + 2
		end
	end

	local ctx = {
		columns = vim.o.columns,
		current_buf = current_buf,
		effective_active = effective,
		anchor_bufnr = anchor_bufnr,
		visible_bufs = visible_bufs,
		sidebar_winid = sidebar_winid,
		sidebar_width = sidebar_width,
		sidebar_title = sidebar_title,
		listed_buffers = listed,
		names_by_buf = names,
		icons_by_buf = icons_by_buf,
		modified_by_buf = modified_by_buf,
		diag_by_buf = diag_by_buf,
		tabpages = tabpages,
		current_tabnr = current_tabnr,
		tabpages_width = tabpages_width,
	}

	-- Right-side toggle buttons (day/night, hidden, gitignored) render with an
	-- icon + text label when there's room, and collapse to icon-only when the
	-- full-label width would force the buffer list to truncate — the buffer
	-- list always wins the space fight over button legibility.
	local toggle_button = require("beast.libs.tabline.sections.toggle_button")
	local visibility = require("beast.libs.tabline.sections.visibility")
	local pid_section = require("beast.libs.tabline.sections.pid")

	local pid_width = config.show_pid and pid_section.width() or 0

	local full_buttons_width = toggle_button.width(false) + visibility.width(false) + pid_width
	local available_full = ctx.columns - (sidebar_width or 0) - tabpages_width - full_buttons_width

	local natural_width = 0
	for _, bufnr in ipairs(listed) do
		natural_width = natural_width + truncate.estimate_cell_width(bufnr, ctx, bufnr == anchor_bufnr)
	end

	local compact = natural_width > available_full
	ctx.buttons_compact = compact
	ctx.toggle_button_width = toggle_button.width(compact)
	ctx.visibility_width = visibility.width(compact)
	ctx.pid_width = pid_width

	return ctx
end

return M
