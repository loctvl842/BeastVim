--- Reads a paginated list endpoint of a forge page by page, whichever CLI makes the request.
--- `PAGES` pages are kept; one more is read only to tell whether the list was cut short.

---@class Beast.Finder.Pager.Page
---@field list? table[] decoded page
---@field error? Beast.Finder.Gh.Error

---@class Beast.Finder.Pager.Result
---@field items? any[]
---@field truncated? boolean the list has more than `PAGES` pages
---@field error? Beast.Finder.Gh.Error

local forge = require("beast.libs.finder.source.forge")

---@class Beast.Finder.Pager
local M = {}

M.PER_PAGE = 100
M.PAGES = 3

--- `run(page)` reads one page (inside a task, with `forge.exec`) and returns the decoded list or an error.
--- `cb` runs on the main loop, and never after `close()`.
---@generic T
---@param name string "GitHub" or "GitLab"
---@param run fun(page: integer): Beast.Finder.Pager.Page
---@param normalize fun(raw: table): T
---@param cb fun(result: Beast.Finder.Pager.Result)
---@return Beast.Finder.Gh.Handle
function M.collect(name, run, normalize, cb)
	return forge.start(name, function()
		local out = {}
		for page = 1, M.PAGES + 1 do
			local res = run(page)
			if res.error then
				return { error = res.error }
			end
			local list = res.list ---@cast list table[]
			-- The page after the last one we keep only tells whether the list was cut short.
			if page > M.PAGES then
				return { items = out, truncated = #list > 0 }
			end
			for _, raw in ipairs(list) do
				out[#out + 1] = normalize(raw)
			end
			if #list < M.PER_PAGE then
				break
			end
		end
		return { items = out }
	end, cb)
end

return M
