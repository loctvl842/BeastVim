local git = require("beast.libs.explorer.git")
local state = require("beast.libs.explorer.state")
local sticky = require("beast.libs.explorer.sticky")
local ui = require("beast.libs.explorer.ui")

local uv = vim.uv

local log = Log.get("explorer")

local M = {}

-- Dirty dirs accumulated during the debounce window.
---@type table<string, boolean>
local dirty_dirs = {}

local DEBOUNCE_MS = 100

-- Root of the git repo whose `.git` is being watched; nil when not watching.
---@type string?
local git_root = nil

-- Unsubscribes from the shared git dir watcher (`Util.gitdir.watch`); nil when not subscribed.
---@type (fun())?
local git_unsub = nil

-- Key in `state.watchers` that cannot collide with an absolute directory path.
local TREE_KEY = "<tree>"

local function on_git_done()
	-- stylua: ignore
	if not (state.view and state.view:is_valid()) then return end
	ui.flush()
	sticky.refresh()
end

local function flush()
	if not state.tree or not state.view or not state.view:is_valid() then
		dirty_dirs = {}
		return
	end

	for dir_path in pairs(dirty_dirs) do
		local node = state.tree.nodes[dir_path]
		if node and node.expanded then
			-- refresh() clears expanded + unwatches; expand() re-scans + re-watches.
			state.tree:refresh(dir_path)
			state.tree:expand(node)
		end
	end
	dirty_dirs = {}

	ui.render()
	-- The tree changed on disk, so git markers may have too (debounced, one job per burst).
	git.schedule_refresh(on_git_done)
end

-- Single reusable debouncer for batched refreshes.
---@type Beast.Util.Debouncer?
local debounced_flush = nil

--- Schedule a debounced refresh for `dir_path`.
--- Multiple calls within DEBOUNCE_MS are batched into one render pass.
---@param dir_path string
function M._schedule_refresh(dir_path)
	dirty_dirs[dir_path] = true

	if not debounced_flush then
		debounced_flush = Util.debounce(DEBOUNCE_MS, flush)
	end
	debounced_flush()
end

--- Fast event context: the log is written from the main loop.
---@param path string
---@param err string
local function event_failed(path, err)
	vim.schedule(function()
		log.warn("watch event failed", { path = path, err = err })
	end)
end

--- Create an `fs_event` handle on `path` and store it in `state.watchers[key]`.
--- A handle that fails to start is closed, logged and not stored.
---@param key string
---@param path string
---@param flags uv.fs_event_start.flags
---@param on_event fun(err?: string, filename?: string, events?: table)  fast-event context
---@return boolean started
local function start(key, path, flags, on_event)
	local handle, new_err = uv.new_fs_event()
	if not handle then
		log.warn("watch failed", { path = path, err = new_err })
		return false
	end

	-- `start` returns 0, or nil plus an error message (not an exception): a nil result is a failure.
	local ok, started, start_err = pcall(handle.start, handle, path, flags, on_event)
	if not ok or not started then
		pcall(handle.close, handle)
		log.warn("watch failed", { path = path, err = ok and start_err or started })
		return false
	end

	state.watchers[key] = handle
	return true
end

--- Start watching a directory for filesystem changes.
--- No-op if already watching this path.
---@param dir_path string
function M.watch(dir_path)
	-- stylua: ignore
	if state.watchers[dir_path] then return end

	start(dir_path, dir_path, {}, function(err)
		if err then
			return event_failed(dir_path, err)
		end
		M._schedule_refresh(dir_path)
	end)
end

--- Start the watchers that keep git markers live. No-op when already started or when the tree is
--- not inside a git repository.
---   * the git dir: `git add`, `commit`, `checkout` only touch it, so no directory watcher sees them.
---   * the whole tree root, recursively (macOS and Windows; elsewhere libuv watches the root only):
---     an edit inside a collapsed folder changes that folder's marker, and no per-directory
---     watcher exists for it.
function M.start_git()
	-- stylua: ignore
	if git_root or not state.tree then return end
	local root = git.resolve_root()
	-- stylua: ignore
	if not root then return end

	-- `git add`, `commit`, `switch` rewrite `index` and `HEAD` of the real git dir: `<root>/.git`
	-- for a normal checkout, elsewhere for a linked worktree or a submodule (`.git` is a file).
	local repo = Util.gitdir.find(root)
	local unsub = repo
		and Util.gitdir.watch(repo.git_dir, function(name)
			if name == "index" or name == "HEAD" then
				git.schedule_refresh(on_git_done)
			end
		end)
	local started = unsub and true or false
	git_unsub = unsub or nil

	local tree_root = state.tree.root.path
	started = start(TREE_KEY, tree_root, { recursive = true }, function(err, filename)
		if err then
			return event_failed(tree_root, err)
		end
		-- `.git` is the git dir watcher's job (and its objects churn on every commit).
		-- Anything inside an ignored directory (build output, node_modules) cannot change a marker.
		if not filename or filename == ".git" or vim.startswith(filename, ".git/") then
			return
		end
		if git.is_ignored(tree_root .. "/" .. filename) then
			return
		end
		vim.schedule(function()
			git.schedule_refresh(on_git_done)
		end)
	end) or started
	-- Nothing started (both failed, already warned): stay unstarted so the next open retries.
	if started then
		git_root = root
		log.info("git watcher started", { path = root })
	end
end

--- Stop watching a directory.
---@param dir_path string
function M.unwatch(dir_path)
	local handle = state.watchers[dir_path]
	-- stylua: ignore
	if not handle then return end

	pcall(handle.stop, handle)
	pcall(handle.close, handle)
	state.watchers[dir_path] = nil
end

--- Stop all watchers and clear the table.
function M.stop_all()
	for dir_path, handle in pairs(state.watchers) do
		pcall(handle.stop, handle)
		pcall(handle.close, handle)
		state.watchers[dir_path] = nil
	end

	dirty_dirs = {}

	if git_unsub then
		git_unsub()
		git_unsub = nil
	end

	if git_root then
		log.info("git watcher stopped", { path = git_root })
		git_root = nil
	end

	if debounced_flush then
		debounced_flush:close()
		debounced_flush = nil
	end
end

return M
