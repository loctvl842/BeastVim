local View = require("beast.libs.view")
local config = require("beast.libs.finder.config")

local spinner_sets = {
	{ "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" },
	{ "·", "◦", "○", "◎", "⦿", "◎", "○", "◦" },
	{ "○", "◌", "◎", "◍", "●", "◍", "◎", "◌" },
	{ "🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘" },
}
local SPINNER_INTERVAL_MS = 80

---@class Beast.Finder.InputView : Beast.View.Instance
---@field ns integer
---@field _title? string the full title (the border shows it fitted to the width)
---@field _debounced Beast.Util.Debouncer|nil
---@field _on_change fun() reads the prompt and hands its text to the level
---@field _spinner_timer uv.uv_timer_t|nil
---@field _spinner_frame integer
---@field _spinner_extmark integer|nil
---@field _count_extmark integer|nil
---@overload fun(buf?: integer, win?: integer, ns: integer): Beast.Finder.InputView
local InputView = View:extend(
	---@param obj Beast.Finder.InputView
	function(obj, ns)
		obj.ns = ns
		obj._debounced = nil
		obj._spinner_timer = nil
		obj._spinner_frame = 0
		obj._spinner_extmark = nil
		obj._count_extmark = nil
	end
)

---@class Beast.Finder.UI.Input
local M = {}

---@param on_change fun(text: string)
---@param total_w integer width for the input window
---@param total_h integer height for the input window
---@param win_row integer top row of the picker layout
---@param win_col integer left col of the picker layout
---@param title? string title displayed in the input border
---@param debounce_ms? integer override debounce interval
---@param border? table border chars
---@param card? boolean card style: filled panel, extra left padding before the prompt icon
---@param initial_text? string text the prompt starts with, cursor at its end
function M.create(on_change, total_w, total_h, win_row, win_col, title, debounce_ms, border, card, initial_text)
	local buf = View.buf.new("beast-finder-input")
	vim.bo[buf].buftype = "prompt"

	local ns = vim.api.nvim_create_namespace("beast-finder-input")

	local display_title = title ~= "" and (" " .. M.fit_title(title or "Find", total_w) .. " ") or nil

	-- Input: top-left panel with full border. Right side junctions connect to preview.
	-- Bottom border ├─┤ is the visual separator between input and list.
	local win = vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = total_w,
		height = total_h,
		row = win_row,
		col = win_col,
		style = "minimal",
		border = border or { "╭", "─", "┬", "│", "┤", "─", "├", "│" },
		title = display_title,
		title_pos = display_title and "center" or nil,
		zindex = 103,
	})

	View.win.wo(win, "winpinned", true) -- `:only` and `:fclose` must not tear the picker apart
	View.win.wo(win, "cursorline", false)
	-- Card style takes its colors from the picker's frozen highlight namespace (winhl would be ignored).
	if not card then
		View.win.wo(win, "winhl", "Normal:BeastFinderInputNormal,FloatBorder:BeastFinderBorder,FloatTitle:BeastFinderInputTitle")
	end

	local view = InputView(buf, win, ns)
	view._title = title

	-- Set prompt prefix so the buffer line contains the prefix text
	local prefix = config.prompt_prefix
	if prefix ~= "" then
		vim.fn.prompt_setprompt(buf, prefix)
	end

	if initial_text and initial_text ~= "" then
		vim.api.nvim_buf_set_lines(buf, 0, 1, false, { prefix .. initial_text })
	end

	-- Highlight the prompt prefix (safe now that the line has content)
	local prefix_len = #prefix
	if prefix_len > 0 then
		vim.api.nvim_buf_set_extmark(buf, ns, 0, 0, {
			end_col = prefix_len,
			hl_group = card and "BeastFinderCardInputPrefix" or "BeastFinderInputPromptPrefix",
		})
	end

	if card then
		-- Virtual left padding: the buffer text (and the prefix stripped by get_text) stays untouched.
		vim.api.nvim_buf_set_extmark(buf, ns, 0, 0, { virt_text = { { "  " } }, virt_text_pos = "inline" })
	end

	view._on_change = function()
		-- stylua: ignore
		if not view:is_valid() then return end
		on_change(M.get_text(view))
	end
	M.set_debounce(view, debounce_ms)
	vim.api.nvim_create_autocmd({ "TextChangedI", "TextChanged" }, {
		buf = buf,
		callback = function()
			if view._debounced then
				view._debounced()
			end
		end,
	})

	vim.api.nvim_create_autocmd("BufWipeout", {
		buf = buf,
		once = true,
		callback = function()
			if view._debounced then
				view._debounced:close()
				view._debounced = nil
			end

			M.stop_spinner(view)
		end,
	})

	vim.cmd("startinsert!")

	return view
end

---@param view Beast.Finder.InputView
---@return string
function M.get_text(view)
	-- stylua: ignore
	if not view:is_valid() then return "" end

	local lines = vim.api.nvim_buf_get_lines(view.buf, 0, 1, false)
	local text = lines[1] or ""

	-- Strip the prompt prefix set by prompt_setprompt
	local prefix = config.prompt_prefix
	if prefix ~= "" and text:sub(1, #prefix) == prefix then
		text = text:sub(#prefix + 1)
	end
	return text
end

--- Replace the prompt text (the prefix stays), cursor at its end.
--- The write can echo back as a change event: the caller skips the search for it.
---@param view Beast.Finder.InputView
---@param text string
function M.set_text(view, text)
	-- stylua: ignore
	if not view:is_valid() then return end
	local prefix = config.prompt_prefix
	vim.api.nvim_buf_set_lines(view.buf, 0, 1, false, { prefix .. text })
	if vim.api.nvim_get_current_win() == view.win then
		pcall(vim.api.nvim_win_set_cursor, view.win, { 1, #prefix + #text })
	end
end

--- Replace the title shown in the prompt border.
---@param view Beast.Finder.InputView
---@param title string
function M.set_title(view, title)
	-- stylua: ignore
	if not view:is_valid() then return end
	view._title = title
	pcall(
		vim.api.nvim_win_set_config,
		view.win,
		{ title = " " .. M.fit_title(title, vim.api.nvim_win_get_width(view.win)) .. " ", title_pos = "center" }
	)
end

--- A long title (the whole chain of pickers) loses its middle to "..." so it fits the border.
---@param title string
---@param width integer width of the prompt window
---@return string
function M.fit_title(title, width)
	return require("beast.libs.finder.format").trim_middle(title, math.max(8, width - 6))
end

--- Fit the title again (the window changed size).
---@param view Beast.Finder.InputView
function M.refit_title(view)
	if view._title then
		M.set_title(view, view._title)
	end
end

--- How long typing must pause before the prompt's text is searched (nil: the default). A change still
--- waiting out the old interval is dropped: the caller reads the prompt itself when it switches levels.
---@param view Beast.Finder.InputView
---@param debounce_ms? integer
function M.set_debounce(view, debounce_ms)
	if view._debounced then
		view._debounced:close()
	end
	view._debounced = Util.debounce(debounce_ms or config.debounce.normal_ms, view._on_change)
end

--- True while the prompt still has work coming: a change waiting out the debounce (or queued to be
--- searched), or the spinner going, which the pipelines stop only after their last render.
---@param view Beast.Finder.InputView
---@return boolean
function M.pending(view)
	return view._spinner_timer ~= nil or (view._debounced ~= nil and view._debounced:pending())
end

--- Show (or with nil, clear) a right-aligned dim label in the prompt row, e.g. the result count.
---@param view Beast.Finder.InputView
---@param text? string
function M.set_count(view, text)
	-- stylua: ignore
	if not view:is_valid() then return end
	if view._count_extmark then
		pcall(vim.api.nvim_buf_del_extmark, view.buf, view.ns, view._count_extmark)
		view._count_extmark = nil
	end
	if text and text ~= "" then
		view._count_extmark = vim.api.nvim_buf_set_extmark(view.buf, view.ns, 0, 0, {
			virt_text = { { text, "BeastFinderListDir" } },
			virt_text_pos = "right_align",
		})
	end
end

--- Show a spinning indicator right-aligned in the input window
---@param view Beast.Finder.InputView
function M.start_spinner(view)
	-- stylua: ignore
	if view._spinner_timer and not view._spinner_timer:is_closing() then return end

	local frames = spinner_sets[math.random(#spinner_sets)]
	view._spinner_frame = 0
	view._spinner_timer = assert(vim.uv.new_timer(), "failed to create spinner timer")

	local function tick()
		-- stylua: ignore
		if not view:is_valid() then return end
		view._spinner_frame = (view._spinner_frame % #frames) + 1
		local frame = frames[view._spinner_frame]

		-- Clear previous extmark
		if view._spinner_extmark then
			pcall(vim.api.nvim_buf_del_extmark, view.buf, view.ns, view._spinner_extmark)
		end
		view._spinner_extmark = vim.api.nvim_buf_set_extmark(view.buf, view.ns, 0, 0, {
			virt_text = { { frame, "BeastFinderSpinner" } },
			virt_text_pos = "right_align",
		})
		vim.cmd("redraw")
	end

	tick()
	view._spinner_timer:start(SPINNER_INTERVAL_MS, SPINNER_INTERVAL_MS, vim.schedule_wrap(tick))
end

--- Stop the spinning indicator
---@param view Beast.Finder.InputView
function M.stop_spinner(view)
	if view._spinner_timer and not view._spinner_timer:is_closing() then
		view._spinner_timer:stop()
		view._spinner_timer:close()
	end
	view._spinner_timer = nil

	if view._spinner_extmark and view:is_valid() then
		pcall(vim.api.nvim_buf_del_extmark, view.buf, view.ns, view._spinner_extmark)
		view._spinner_extmark = nil
	end
end

return M
