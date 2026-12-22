-- Git directory discovery, shared by every lib that needs the real git dir of a folder.
--
-- A normal checkout has `<root>/.git` as a directory. A linked worktree and a submodule have
-- `<root>/.git` as a FILE holding `gitdir: <path>` (absolute for a worktree, usually relative for
-- a submodule); the real git dir, with the `index` and `HEAD` that `git add`, `commit` and
-- `switch` rewrite, lives where that path points.
--
-- Synchronous on purpose (a few `stat` calls, no process): the statusline and watcher setup
-- cannot wait for `git rev-parse`.

local uv = vim.uv

local log = Log.get("gitdir")

---@class beast.util.gitdir
local M = {}

---@class Beast.Util.GitDir
---@field root string   Folder that holds `.git`
---@field git_dir string  Absolute path of the real git directory

--- The real git dir `<dir>/.git` stands for, or nil when it is not one.
---@param dir string
---@return string?
local function git_dir_of(dir)
	local dotgit = vim.fs.joinpath(dir, ".git")
	local stat = uv.fs_stat(dotgit)
	if not stat then
		return nil
	end

	-- Resolved, so the same repo reached through a symlinked path gives the same watcher key.
	if stat.type == "directory" then
		return uv.fs_realpath(dotgit)
	end
	if stat.type ~= "file" then
		return nil
	end

	local f = io.open(dotgit)
	if not f then
		return nil
	end
	local line = f:read("*l")
	f:close()
	local target = line and line:match("^gitdir:%s*(.-)%s*$")
	if not target or target == "" then
		return nil
	end
	-- A relative target is relative to the folder that holds the `.git` file.
	local absolute = vim.startswith(target, "/") or target:match("^%a:[/\\]")
	local git_dir = uv.fs_realpath(absolute and target or vim.fs.joinpath(dir, target))

	-- A dangling worktree (its folder was removed) points at a dir with no HEAD: not a git dir.
	if git_dir and uv.fs_stat(vim.fs.joinpath(git_dir, "HEAD")) then
		return git_dir
	end
	return nil
end

--- Find the git repository that holds `dir`: the nearest folder upward with a usable `.git`.
--- Not cached: callers on a hot path keep their own memo.
---@param dir string  Any folder inside the repository
---@return Beast.Util.GitDir?
function M.find(dir)
	if not dir or dir == "" then
		return nil
	end
	local d = vim.fs.normalize(dir)
	while true do
		local git_dir = git_dir_of(d)
		if git_dir then
			return { root = d, git_dir = git_dir }
		end
		local parent = vim.fs.dirname(d)
		if not parent or parent == d then
			return nil
		end
		d = parent
	end
end

-- One `fs_event` per git dir, shared by every subscriber: `git_dir -> { handle, subs }`, where
-- `subs` maps a unique token to the subscriber's callback.
---@type table<string, { handle: uv.uv_fs_event_t, subs: table<table, fun(name: string)> }>
local watched = {}

--- Watch a git dir. `fn(name)` runs on the main loop with the name of the file that changed inside
--- it (`index`, `HEAD`, ...); filter on it. `*.lock` files, which come and go inside every git
--- command, are never reported. The directory is watched, not single files, because git replaces
--- `index` and `HEAD` by renaming a lock file over them, which would orphan a file-level watch.
---
--- The handle is shared by all subscribers of the same dir and closed with the last unsubscribe.
---@param git_dir string  `find(...).git_dir`
---@param fn fun(name: string)
---@return (fun())|false unsubscribe  False when the watch could not start (logged once); retry later
function M.watch(git_dir, fn)
	local entry = watched[git_dir]
	if not entry then
		local handle, new_err = uv.new_fs_event()
		if not handle then
			log.warn("watch failed", { path = git_dir, err = new_err })
			return false
		end
		entry = { handle = handle, subs = {} }

		local function on_event(err, filename)
			if err then
				return vim.schedule(function()
					log.warn("watch event failed", { path = git_dir, err = err })
				end)
			end
			if not filename or vim.endswith(filename, ".lock") then
				return
			end
			vim.schedule(function()
				-- A snapshot: a callback may unsubscribe itself or another one.
				for _, sub in ipairs(vim.tbl_values(entry.subs)) do
					local ok, sub_err = pcall(sub, filename)
					if not ok then
						log.error("subscriber failed", { path = git_dir, err = sub_err })
					end
				end
			end)
		end

		-- `start` returns 0, or nil plus an error message (not an exception): a nil result is a failure.
		local ok, started, start_err = pcall(handle.start, handle, git_dir, {}, on_event)
		if not ok or not started then
			pcall(handle.close, handle)
			log.warn("watch failed", { path = git_dir, err = ok and start_err or started })
			return false
		end
		watched[git_dir] = entry
	end

	local token = {}
	entry.subs[token] = fn
	return function()
		-- stylua: ignore
		if not entry.subs[token] then return end
		entry.subs[token] = nil
		if next(entry.subs) == nil then
			pcall(entry.handle.stop, entry.handle)
			pcall(entry.handle.close, entry.handle)
			watched[git_dir] = nil
		end
	end
end

return M
