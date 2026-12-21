local ops = require("beast.libs.explorer.ops")

local M = setmetatable({}, {
	__call = function(t, ...)
		return t.run(...)
	end,
})

--- Always mapped: it cancels a running operation even where there is no search to leave.
---@return boolean
function M.available()
	return true
end

--- Cancel the running operation; with none running, leave search mode with the cursor on the row it
--- was on (only when the finder, and so search, is available).
function M.run()
	if ops.cancel() then
		return
	end
	if require("beast.libs.explorer.actions.search").available() then
		require("beast.libs.explorer.search").exit()
	end
end

return M
