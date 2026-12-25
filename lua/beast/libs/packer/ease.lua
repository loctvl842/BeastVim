--- One step of the install page's percent follower. Pure, so the timing is testable without a clock.
local M = {}

--- Move `shown` toward `target` by a fraction of the remaining distance, at least half a percent,
--- never past the target and never backwards (a lower target snaps).
---@param shown number current displayed percent
---@param target number real percent
---@param smoothing number fraction of the remaining distance per step, 0.05..1.0
---@return number
function M.step(shown, target, smoothing)
	if target <= shown then
		return target
	end
	return math.min(target, shown + math.max(0.5, (target - shown) * smoothing))
end

return M
