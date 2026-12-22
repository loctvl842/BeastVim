-- Persistent content index for live_grep prefiltering.
--
-- Enumerates the repo once (via `rg --files`, so .gitignore is honored) and
-- reads every file's bigrams into a bitset matrix — but that heavy scan runs in
-- a *separate headless `nvim` process* (see scripts/build-finder-index.lua),
-- which serializes the finished index to a binary cache file. The editor spawns
-- that builder, and on exit loads the file with one `ffi.copy` (a fast memcpy),
-- so the main loop is never blocked no matter how large the repo (2.1 GB / 90k+
-- files). A query maps to bigram keys, ANDs columns, and returns absolute
-- candidate paths — or nil when nothing prunes (full scan).
--
-- The cache file is a per-session IPC handoff, rebuilt every launch (never
-- reused across sessions), so the index always reflects current content and the
-- no-false-negative guarantee holds without stale-cache revalidation.
--
-- One index per root. Rebuilds when the cwd changes. Freshness within a session
-- is layered on via an fs_event watcher (refresh/tombstone).

local uv = vim.uv
local extract = require("beast.libs.finder.source.live_grep.engine.extract")
local serialize = require("beast.libs.finder.source.live_grep.engine.serialize")

local log = Log.get("finder")

local M = {}

---@class Beast.Finder.Index
---@field root string
---@field files string[] absolute paths, id = position - 1
---@field bigram Beast.Finder.Bigram
---@field ready boolean true once the content scan finished
---@field skipped integer oversize files skipped during refresh (build-time skips happen in the child)
---@field max_file_size integer
---@field build_ms number
---@field id_of table<string, integer> abs path -> 0-based file id
---@field dead table<integer, boolean> tombstoned ids (deleted on disk)
---@field watcher uv.uv_fs_event_t? recursive root watcher
---@field gitignored boolean whether gitignored files were included when this index was built
local Index = {}
Index.__index = Index

---@type Beast.Finder.Index?
local current = nil

-- Resolve the plugin's lua/ root and its sibling scripts/ dir from this file's
-- own path, so the builder child (which runs `--clean`, i.e. no runtimepath) can
-- set package.path and locate its entry script regardless of where BeastVim is
-- installed. .../lua/beast/libs/finder/source/live_grep/engine/index.lua -> .../lua
local SELF = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p")
local LUA_ROOT = vim.fn.fnamemodify(SELF, ":h:h:h:h:h:h:h")
local BUILDER_SCRIPT = vim.fn.fnamemodify(LUA_ROOT, ":h") .. "/scripts/build-finder-index.lua"

--- Per-root binary cache file (overwritten each build). Named `<basename>-<hash>`
--- so it's identifiable at a glance while staying filesystem-safe. Two roots that
--- collide on the hash just trigger a rebuild — serialize.read rejects a file
--- whose stored root_hash doesn't match, so a collision is safe (never loaded).
---@param root string
---@return string
local function cache_path(root)
	local dir = vim.fn.stdpath("cache") .. "/beast/finder"
	vim.fn.mkdir(dir, "p")
	local name = vim.fn.fnamemodify(root, ":t"):gsub("[^%w%-_.]", "_")
	if name == "" then
		name = "root"
	end
	return string.format("%s/%s-%08x.idx", dir, name, serialize.fnv1a(root))
end

-- The in-flight builder subprocess (module-local). A superseding build (e.g. a
-- cwd switch) kills the previous one so a stale child can't race the new index.
---@type uv.uv_process_t?
local inflight = nil

local function kill_inflight()
	if inflight then
		pcall(function()
			inflight:kill("sigterm")
			if not inflight:is_closing() then
				inflight:close()
			end
		end)
		inflight = nil
	end
end

--- Wrap a loaded index as the current singleton and start watching for changes.
---@param root string
---@param loaded { bigram: Beast.Finder.Bigram, files: string[] }
---@param opts { max_file_size: integer, gitignored?: boolean }
---@param build_ms number
---@return Beast.Finder.Index
local function install(root, loaded, opts, build_ms)
	local self = setmetatable({
		root = root,
		files = loaded.files,
		bigram = loaded.bigram,
		ready = true,
		skipped = 0,
		max_file_size = opts.max_file_size,
		build_ms = build_ms,
		id_of = {},
		dead = {},
		watcher = nil,
		gitignored = opts.gitignored or false,
	}, Index)
	for i, path in ipairs(loaded.files) do
		self.id_of[path] = i - 1
	end
	if current then
		current:stop()
	end
	current = self
	self:watch()
	return self
end

--- Build an index for root in a separate process, then load it. on_done fires on
--- the main loop with the ready index, or nil when the build/load fails (caller
--- falls back to a full rg scan). The heavy content scan runs in a headless
--- child, so the editor's loop is never blocked by it.
---@param root string
---@param opts { max_files: integer, max_file_size: integer, max_cols?: integer, gitignored?: boolean }
---@param on_done fun(index: Beast.Finder.Index?)
function M.build(root, opts, on_done)
	kill_inflight()
	local out = cache_path(root)
	local t0 = uv.hrtime()
	log.info("index build started", { path = root })

	-- uv.spawn replaces (not augments) the child's env, so pass the current
	-- environment through explicitly — otherwise the child loses PATH and can't
	-- find `rg`.
	local environ = vim.fn.environ()
	environ.BEAST_FINDER_LUA_ROOT = LUA_ROOT
	environ.BEAST_FINDER_ROOT = root
	environ.BEAST_FINDER_OUT = out
	environ.BEAST_FINDER_MAX_FILES = tostring(opts.max_files)
	environ.BEAST_FINDER_MAX_FILE_SIZE = tostring(opts.max_file_size)
	if opts.max_cols then
		environ.BEAST_FINDER_MAX_COLS = tostring(opts.max_cols)
	end
	if opts.gitignored then
		environ.BEAST_FINDER_GITIGNORED = "1"
	end
	local env = {}
	for k, v in pairs(environ) do
		env[#env + 1] = k .. "=" .. v
	end

	local handle, spawn_err
	handle, spawn_err = uv.spawn(vim.v.progpath, {
		args = { "--headless", "--clean", "-l", BUILDER_SCRIPT },
		env = env,
		stdio = { nil, nil, nil },
		hide = true,
	}, function(code)
		inflight = nil
		if handle and not handle:is_closing() then
			handle:close()
		end
		vim.schedule(function()
			local loaded = code == 0 and serialize.read(out, root) or nil
			if not loaded then
				if code ~= 0 then
					log.warn("index build failed", { path = root, code = code })
				else
					log.warn("index load failed", { path = root })
				end
				on_done(nil)
				return
			end
			local self = install(root, loaded, opts, (uv.hrtime() - t0) / 1e6)
			log.info("index ready", { path = root, files = #self.files, ms = math.floor(self.build_ms) })
			Toast(string.format("beast.finder: bigram index ready — %d files in %.0fms", #self.files, self.build_ms), vim.log.levels.INFO)
			on_done(self)
		end)
	end)

	if not handle then
		log.warn("index spawn failed", { path = root, err = spawn_err })
		on_done(nil)
		return
	end
	inflight = handle
end

--- Proactively rebuild the current root's index when `gitignored` toggles,
--- rather than waiting for the next query to discover staleness via `M.get`
--- (which still happens as a fallback — this just gives the background scan
--- a head start so it's more likely ready by the time the user actually
--- types). No-op if no index has been built for any root yet, or the `hidden`
--- flag toggled instead (that one never invalidates — see the note on
--- `list_files` in engine/builder.lua).
function M.setup()
	local group = vim.api.nvim_create_augroup("BeastFinderIndex", { clear = true })
	vim.api.nvim_create_autocmd("User", {
		group = group,
		pattern = "BeastVisibilityChanged",
		callback = function(ev)
			-- stylua: ignore
			if not current or ev.data.key ~= "gitignored" then return end
			local engine = require("beast.libs.finder.config").engine
			M.build(current.root, {
				max_files = engine.max_files,
				max_file_size = engine.max_file_size,
				max_cols = engine.max_cols,
				gitignored = require("beast.visibility").gitignored,
			}, function() end)
		end,
	})
end

--- Read one file (1-based) and feed its bigrams. Oversize and binary files are skipped.
---@param id integer
function Index:scan_file(id)
	local fd = uv.fs_open(self.files[id], "r", 420)
	if not fd then
		return
	end
	local st = uv.fs_fstat(fd)
	if st and st.size <= self.max_file_size then
		local data = uv.fs_read(fd, st.size, 0)
		-- NUL byte = binary (rg's own heuristic): leave it bit-less so it is never a survivor.
		if data and not data:find("\0", 1, true) then
			self.bigram:add(id - 1, data)
		end
	else
		self.skipped = self.skipped + 1
	end
	uv.fs_close(fd)
end

--- Candidate absolute paths for a query, or nil to fall back to a full scan.
---@param query string
---@return string[]?
function Index:query(query)
	local keys = extract.keys(query)
	if #keys == 0 then
		return nil
	end
	local ids = self.bigram:query(keys)
	if not ids then
		return nil
	end
	local paths = {}
	for _, id in ipairs(ids) do
		if not self.dead[id] then
			paths[#paths + 1] = self.files[id + 1]
		end
	end
	return paths
end

--- Re-index a changed/new file; tombstone a deleted one. Re-adding only sets
--- more bits (a superset — rg still verifies), so freshness never drops a
--- match. New files get a fresh id; deletes are filtered out at query time.
---@param abs string absolute path
function Index:refresh(abs)
	local exists = uv.fs_stat(abs) ~= nil
	local id = self.id_of[abs]
	if not exists then
		if id then
			self.dead[id] = true
		end
		return
	end
	if not id then
		if #self.files >= self.bigram.words * 32 then
			return -- index full; new file searched only by rg's full-scan fallback
		end
		self.files[#self.files + 1] = abs
		id = #self.files - 1
		self.id_of[abs] = id
	end
	self.dead[id] = nil
	self:scan_file(id + 1)
end

--- Watch the root recursively; debounce bursts and refresh changed paths.
function Index:watch()
	local w = uv.new_fs_event()
	if not w then
		return
	end
	self.watcher = w
	local pending = {}
	w:start(self.root, { recursive = true }, function(err, fname)
		if err or not fname then
			return
		end
		local abs = fname:sub(1, 1) == "/" and fname or (self.root .. "/" .. fname)
		if pending[abs] then
			return
		end
		pending[abs] = true
		vim.defer_fn(function()
			pending[abs] = nil
			self:refresh(abs)
		end, 200)
	end)
end

--- Stop watching and forget the singleton.
function Index:stop()
	if self.watcher then
		pcall(function()
			self.watcher:stop()
			self.watcher:close()
		end)
		self.watcher = nil
	end
	if current == self then
		current = nil
	end
end

--- The ready index for root, or nil if none/cwd changed/stale.
--- "Stale" here means built with a different `gitignored` setting than the
--- shared visibility state currently wants — the survivor set the index
--- enumerated (via `rg --files`) structurally can't contain gitignored files
--- unless it was built with `gitignored = true`, so a mismatch here can't be
--- patched post-hoc and must fall through to a rebuild (handled by the caller,
--- `prefilter()` in live_grep/init.lua, which already rebuilds on a `nil` get()
--- and falls back to a full scan for the query in flight).
---@param root string
---@return Beast.Finder.Index?
function M.get(root)
	if current and current.ready and current.root == root and current.gitignored == require("beast.visibility").gitignored then
		return current
	end
	return nil
end

--- Stats for `:checkhealth`.
---@return { files: integer, skipped: integer, columns: integer, bytes: integer, build_ms: number }?
function M.report()
	if not current then
		return nil
	end
	local s = current.bigram:stats()
	return {
		files = #current.files,
		skipped = current.skipped,
		columns = s.columns,
		bytes = s.bytes,
		build_ms = current.build_ms,
	}
end

return M
