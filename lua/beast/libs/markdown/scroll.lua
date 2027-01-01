--- A row of a wrapped table goes on below its line, and Neovim does not scroll to what is below the
--- cursor's line: at the bottom of a window only the first screen row of it would show. This scrolls
--- when the cursor moves onto such a row. Scrolling by hand never leaves the cursor on a cut off row,
--- so it is not affected.
local api = vim.api

local M = {}

---Per window, the line the cursor was on last.
---@type table<integer, integer>
local seen = {}

---@param win integer
function M.remember(win)
	seen[win] = api.nvim_win_get_cursor(win)[1]
end

---@param win integer
function M.forget(win)
	seen[win] = nil
end

---@return integer lines the lib draws under `row`
local function lines_under(buf, ns, row)
	local count = 0
	for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, ns, { row, 0 }, { row, -1 }, { details = true })) do
		local details = mark[4]
		if details.virt_lines and not details.virt_lines_above then
			count = count + #details.virt_lines
		end
	end
	return count
end

---The cursor of `win` moved: when it is on another line with rows under it, bring them in view.
---@param win integer
---@param ns integer
---@param stopped? boolean a smooth scroll has just ended: do not animate what this moves
function M.follow(win, ns, stopped)
	-- an animation walks the cursor to where the view is going: that was decided before it started
	local smooth = package.loaded["beast.libs.scroll"]
	-- stylua: ignore
	if smooth and smooth.is_animating(win) then return end
	local before, lnum = seen[win], api.nvim_win_get_cursor(win)[1]
	seen[win] = lnum
	-- stylua: ignore
	if before == lnum then return end
	local under = lines_under(api.nvim_win_get_buf(win), ns, lnum - 1)
	-- stylua: ignore
	if under == 0 then return end

	local view = api.nvim_win_call(win, vim.fn.winsaveview)
	local height = api.nvim_win_get_height(win) - vim.fn.getwininfo(win)[1].winbar
	---Virtual rows above line `l`: what the top line may show of them is `topfill`.
	local function filler(l)
		return api.nvim_win_text_height(win, { start_row = l - 1, end_row = l - 1 }).fill
	end
	local top, fill = view.topline, view.topfill
	while true do
		-- Neovim counts the lines under a row with the next one: the cursor's own are added here
		local text = api.nvim_win_text_height(win, { start_row = top - 1, end_row = lnum - 1 })
		local excess = text.all - filler(top) + fill + under - height
		if excess > 0 and fill > 0 then
			fill = math.max(0, fill - excess)
		elseif excess > 0 and top < lnum then
			top = top + 1
			fill = filler(top)
		else
			break
		end
	end
	if top ~= view.topline or fill ~= view.topfill then
		api.nvim_win_call(win, function()
			vim.fn.winrestview({ topline = top, topfill = fill })
		end)
		if stopped and smooth then
			smooth.settle(win)
		end
	end
end

return M
