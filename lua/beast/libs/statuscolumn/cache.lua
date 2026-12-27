-- Per-window render state, rebuilt once per redraw.
--
--   per_win[win] = {
--     tick                   = integer, -- display_tick the state was built for
--     buf                    = integer, -- buffer at that time
--     disabled, signs_off, number, relativenumber, numberwidth, -- facts every line needs
--     signs = table,                    -- lnum -> signs.row(), filled as lines are drawn
--   }
--
-- `bump_window(win, tick, buf)` is called once per rendered line and returns true when the state is new
-- (the tick or the buffer changed, or there is no tick to compare: 0 without FFI). The caller fills a new state.
-- `drop_win(win)` is called from WinClosed, `reset()` from setup() and when a
-- number option is set.

local M = {}

---@class Beast.Statuscolumn.WinState
---@field tick integer
---@field buf integer
---@field disabled boolean The lib renders nothing for this buffer
---@field signs_off boolean Big buffer: line numbers only
---@field number boolean
---@field relativenumber boolean
---@field numberwidth integer
---@field signs table<integer, table<Beast.Statuscolumn.SignClass, Beast.Statuscolumn.Sign>>

---@type table<integer, Beast.Statuscolumn.WinState>
local per_win = {}

---@param win integer
---@param tick integer
---@param buf integer
---@return Beast.Statuscolumn.WinState state
---@return boolean invalidated
function M.bump_window(win, tick, buf)
	local entry = per_win[win]
	if entry and tick ~= 0 and entry.tick == tick and entry.buf == buf then
		return entry, false
	end

	entry = { tick = tick, buf = buf, signs = {} }
	per_win[win] = entry
	return entry, true
end

---@param win integer
function M.drop_win(win)
	per_win[win] = nil
end

function M.reset()
	per_win = {}
end

return M
