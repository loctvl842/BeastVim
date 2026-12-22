-- User-facing messages of the git lib: one Toast titled "Git", and a log entry for failures.
--
--   info(msg, title?) / warn(msg)        → Toast only
--   fail(level, msg, event, ctx?)        → Toast, plus log.<level>(event, ctx)
--
-- `msg` is what the user reads (capitalized, no prefix); `event` is a short constant log message and `ctx`
-- carries the variable data (`err`, `code`, `path`, ...), per the logging convention in DEVELOPMENT.md.

local log = Log.get("git")

local TITLE = "Git"
local levels = vim.log.levels

local M = {}

---@param msg string
---@param title? string overrides "Git" (the blame result names its line)
function M.info(msg, title)
	Toast(msg, levels.INFO, { title = title or TITLE })
end

---@param msg string
function M.warn(msg)
	Toast(msg, levels.WARN, { title = TITLE })
end

---A failure the user sees and the log keeps.
---@param level integer vim.log.levels.WARN | vim.log.levels.ERROR
---@param msg string
---@param event string short constant log message
---@param ctx? table<string, any>
function M.fail(level, msg, event, ctx)
	Toast(msg, level, { title = TITLE })
	if level == levels.ERROR then
		log.error(event, ctx)
	else
		log.warn(event, ctx)
	end
end

return M
