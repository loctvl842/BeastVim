-- Keeps the log directory bounded. Runs once per session, after VimEnter, off the startup path.
--
--   beast.log          live file
--   beast.log-1.gz     newest archive ... beast.log-N.gz (N <= keep_max)
--
-- Rotation never renames the live file. Every writer (this process and every other nvim) opens it
-- with O_APPEND, so the file can be copied to `beast.log-1` and truncated in place while they keep
-- writing. The copy (the only step that grows with the file) and gzip run off the main thread;
-- the rest are a handful of metadata calls. If nvim quits half way, every intermediate state is
-- harmless and the next session resumes: archives numbered with a gap, content present in both
-- the archive and the live file, or a plain `beast.log-1` that the next run compresses.
--
-- A `beast.log.lock` directory (atomic mkdir) keeps two nvims from rotating at once.

local config = require("beast.libs.log.config")

local uv = vim.uv

local M = {}

local LOCK_STALE = 60 -- seconds before another instance's lock is considered abandoned
local DAY = 86400

---@class Beast.Log.Archive
---@field n integer
---@field gz boolean
---@field path string

---@param n integer
---@param gz boolean
---@return string
local function archive_path(n, gz)
	return config.path .. "-" .. n .. (gz and ".gz" or "")
end

---Archives in the log directory, highest number first.
---@return Beast.Log.Archive[]
function M.archives()
	local out = {}
	local req = uv.fs_scandir(config.dir)
	while req do
		local name = uv.fs_scandir_next(req)
		if not name then
			break
		end
		local num, ext = name:match("^beast%.log%-(%d+)(.*)$")
		if num and (ext == "" or ext == ".gz") then
			out[#out + 1] = { n = tonumber(num), gz = ext == ".gz", path = vim.fs.joinpath(config.dir, name) }
		end
	end
	table.sort(out, function(a, b)
		return a.n > b.n
	end)
	return out
end

local function lock_path()
	return config.path .. ".lock"
end

---@return boolean acquired
local function lock()
	if uv.fs_mkdir(lock_path(), 448) then
		return true
	end
	local stat = uv.fs_stat(lock_path())
	if stat and os.time() - stat.mtime.sec > LOCK_STALE then
		uv.fs_rmdir(lock_path())
		return uv.fs_mkdir(lock_path(), 448) and true or false
	end
	return false
end

---Delete archives that are too old or beyond `keep_max`.
---@param list Beast.Log.Archive[]
---@return Beast.Log.Archive[] kept
local function prune(list)
	local cutoff = os.time() - config.keep_days * DAY
	local kept = {}
	for _, a in ipairs(list) do
		local stat = uv.fs_stat(a.path)
		if a.n > config.keep_max or (stat and stat.mtime.sec < cutoff) then
			uv.fs_unlink(a.path)
		else
			kept[#kept + 1] = a
		end
	end
	return kept
end

---Make room for a new `beast.log-1`: each archive moves up one, the last one falls off.
---@param list Beast.Log.Archive[] highest number first
local function shift(list)
	for _, a in ipairs(list) do
		if a.n + 1 > config.keep_max then
			uv.fs_unlink(a.path)
		else
			uv.fs_rename(a.path, archive_path(a.n + 1, a.gz))
		end
	end
end

---@class Beast.Log.Rotated
---@field archive string
---@field bytes integer

---Prune old archives, rotate `beast.log` when it is over `rotate_size`, compress plain archives.
---@param log vim.Log where failures are reported
---@param done? fun(rotated: Beast.Log.Rotated?) called when finished; `rotated` when the live file was rotated
function M.run(log, done)
	done = done or function() end
	if not lock() then
		return done(nil)
	end
	local can_gzip = config.compress and vim.fn.executable("gzip") == 1

	---@param rotated Beast.Log.Rotated?
	local function finish(rotated)
		uv.fs_rmdir(lock_path())
		done(rotated)
	end

	---Run `fn` from a libuv callback: a failure is logged and ends the run instead of being lost.
	local function guard(fn)
		return function(...)
			local ok, err = pcall(fn, ...)
			if not ok then
				log.error("rotation failed", { err = err })
				finish(nil)
			end
		end
	end

	---@param rotated Beast.Log.Rotated?
	local function compress(rotated)
		local plain = {}
		for _, a in ipairs(M.archives()) do
			if not a.gz then
				plain[#plain + 1] = a.path
			end
		end
		if not can_gzip or #plain == 0 then
			return finish(rotated)
		end
		vim.system(
			vim.list_extend({ "gzip", "-f" }, plain),
			{},
			guard(function(out)
				if out.code ~= 0 then
					log.error("gzip failed", { code = out.code, err = out.stderr })
				end
				finish(rotated)
			end)
		)
	end

	guard(function()
		local list = prune(M.archives())
		local stat = uv.fs_stat(config.path)
		if not (stat and stat.size > config.rotate_size) then
			return compress(nil)
		end
		shift(list)
		local archive = archive_path(1, false)
		uv.fs_copyfile(
			config.path,
			archive,
			guard(function(err)
				if err then
					log.error("rotation copy failed", { err = err })
					return finish(nil)
				end
				-- Truncate in place: every writer appends (O_APPEND), so none loses its position.
				local fd = uv.fs_open(config.path, "r+", 420)
				if fd then
					uv.fs_ftruncate(fd, 0)
					uv.fs_close(fd)
				end
				compress({ archive = archive, bytes = stat.size })
			end)
		)
	end)()
end

return M
