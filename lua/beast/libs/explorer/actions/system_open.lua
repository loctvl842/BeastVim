local config = require("beast.libs.explorer.config")
local state = require("beast.libs.explorer.state")

local log = Log.get("explorer")

local M = setmetatable({}, {
	__call = function(t, ...)
		return t.run(...)
	end,
})

function M.run()
	local node = state.current_node({ show_hidden = config.show_hidden })
  -- stylua: ignore
  if not node then return end

	local _, err = vim.ui.open(node.path)
	if err then
		log.error("open failed", { path = node.path, err = err })
		Toast("Failed to open `" .. node.path .. "`:\n- " .. err, vim.log.levels.ERROR, { title = "Explorer" })
	end
end

return M
