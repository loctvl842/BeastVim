-- Per-window render state, rebuilt once per redraw.
--
--   per_win[win] = {
--     tick                   = integer, -- display_tick the state was built for
--     buf                    = integer, -- buffer at that time
--     signs_by_lnum_by_class = table,   -- filled by signs.lua
--   }
--
-- `bump_window(win, tick, buf)` is called once per rendered line and returns true when the state is new
-- (the tick or the buffer changed). `drop_win(win)` is called from WinClosed.

local M = {}

---@class Beast.Statuscolumn.WinState
---@field tick integer
---@field buf integer
---@field signs_by_lnum_by_class table

---@type table<integer, Beast.Statuscolumn.WinState>
local per_win = {}

---@param win integer
---@param tick integer
---@param buf integer
---@return Beast.Statuscolumn.WinState state
---@return boolean invalidated
function M.bump_window(win, tick, buf)
	local entry = per_win[win]
	if entry and entry.tick == tick and entry.buf == buf then
		return entry, false
	end

	entry = { tick = tick, buf = buf, signs_by_lnum_by_class = {} }
	per_win[win] = entry
	return entry, true
end

---@param win integer
function M.drop_win(win)
	per_win[win] = nil
end

return M
