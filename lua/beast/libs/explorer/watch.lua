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
	git.schedule_refresh(function()
		ui.flush()
		sticky.refresh()
	end)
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

--- Create an `fs_event` handle on `path` and store it in `state.watchers[key]`.
--- A handle that fails to start is closed, logged and not stored.
---@param key string
---@param path string
---@param flags uv.fs_event_start_flags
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
			-- Fast event context: the log is written from the main loop.
			vim.schedule(function()
				log.warn("watch event failed", { path = dir_path, err = err })
			end)
			return
		end
		M._schedule_refresh(dir_path)
	end)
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

	if debounced_flush then
		debounced_flush:close()
		debounced_flush = nil
	end
end

return M
