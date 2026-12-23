-- Live refresh of the git signs when git itself changes the staging area or the checked-out commit.
--
-- `git add`, `restore --staged`, `commit`, `switch` run in a terminal rewrite `index` and `HEAD` of the
-- git dir but not the buffer's file, so neither `autoread` nor `FocusGained` notices them. This module
-- keeps ONE subscription per git dir on the shared `Util.gitdir.watch` and, per git dir, the attached
-- buffers to refresh. A burst of git writes is coalesced into one refresh per buffer.
--
--   add(gitdir, buf, refresh)   start (or join) the watch of `gitdir` for `buf`
--   remove(gitdir, buf)         leave it; the last buffer closes the subscription

local config = require("beast.libs.git.config")

local log = Log.get("git")

local M = {}

---@class Beast.Git.WatchEntry
---@field unsub fun() Stops the `Util.gitdir.watch` subscription
---@field bufs table<integer, true> Attached buffers of this git dir
---@field debounce Beast.Util.Debouncer
---@field refresh fun(buf: integer)

---@type table<string, Beast.Git.WatchEntry>
local dirs = {}

--- The key each buffer was added under. `remove` must not recompute it: the real path of a git dir
--- that is gone by then (a removed worktree) differs, and the subscription would leak.
---@type table<integer, string>
local key_by_buf = {}

--- The same repo reached through a symlink must share one watch (`Util.gitdir` keys by real path).
---@param gitdir string
---@return string
local function key_of(gitdir)
	return vim.uv.fs_realpath(gitdir) or gitdir
end

---@param key string
---@param entry Beast.Git.WatchEntry
local function fire(key, entry)
	local n = 0
	for buf in pairs(entry.bufs) do
		if vim.api.nvim_buf_is_valid(buf) then
			n = n + 1
			entry.refresh(buf)
		end
	end
	if n > 0 then
		log.debug("refresh on git change", { path = key, n = n })
	end
end

---@param gitdir string Absolute git dir (`ctx.gitdir`)
---@param buf integer
---@param refresh fun(buf: integer) Refetch index and HEAD of `buf` and repaint its signs
function M.add(gitdir, buf, refresh)
	local key = key_of(gitdir)
	local entry = dirs[key]
	if not entry then
		---@type Beast.Git.WatchEntry
		entry = { bufs = {}, refresh = refresh }
		entry.debounce = Util.debounce(config.debounce_ms, function()
			fire(key, entry)
		end)
		local unsub = Util.gitdir.watch(key, function(name)
			if name == "index" or name == "HEAD" then
				entry.debounce()
			end
		end)
		if not unsub then
			-- Could not start (logged by `Util.gitdir`): store nothing, the next attach retries.
			entry.debounce:close()
			return
		end
		entry.unsub = unsub
		dirs[key] = entry
		log.debug("watching git dir", { path = key })
	end
	entry.bufs[buf] = true
	key_by_buf[buf] = key
end

---@param gitdir string
---@param buf integer
function M.remove(gitdir, buf)
	local key = key_by_buf[buf] or key_of(gitdir)
	key_by_buf[buf] = nil
	local entry = dirs[key]
	if not entry then
		return
	end
	entry.bufs[buf] = nil
	if next(entry.bufs) == nil then
		entry.unsub()
		entry.debounce:close()
		dirs[key] = nil
		log.debug("unwatched git dir", { path = key })
	end
end

return M
