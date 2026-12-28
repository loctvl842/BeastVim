--- Match pipeline: load items once, then re-score locally on each keystroke.
--- Used by: files (async), buffers, help_tags, colorschemes (sync).
---
--- UI-free: everything it needs from its owner goes through a `Beast.Finder.Host`
--- (see host.lua); every deferred callback captures its own `query` and `s` (the
--- per-query state) and stops as soon as that state is aborted or the host says it is
--- no longer alive, so a late answer can never write into a query that replaced it.
local TopK = require("beast.libs.finder.topk")
local config = require("beast.libs.finder.config")
local matcher = require("beast.libs.finder.matcher")

---@class Beast.Finder.Pipeline.Match
local M = {}

local log = Log.get("finder")

--- The list is redrawn at most this often while items are still arriving.
local REDRAW_MS = 16

--- Per-query pipeline state (keyed by query reference).
--- `matcher_task` re-scores cached items (replaced on every `run`). Loading has no task: the
--- source's callback takes each item as it arrives, so a `run` cannot disturb a load.
---@class Beast.Finder.Pipeline.Match.State
---@field match_state? Beast.Finder.MatchState
---@field matcher_task? vim.async.Task
---@field aborted boolean set by `abort`; deferred callbacks check it
---@field generation integer bumped by every `run`, `reload` and `abort`; an older run's answer is dropped
---@field load_id integer identifies the latest load; callbacks of an older one are stale
---@field gc_stopped boolean a load stopped the garbage collector and has not restarted it yet
---@type table<Beast.Finder.Query, Beast.Finder.Pipeline.Match.State>
local registry = setmetatable({}, { __mode = "k" })

---@param query Beast.Finder.Query
---@return Beast.Finder.Pipeline.Match.State
local function get(query)
	if not registry[query] then
		registry[query] = { aborted = false, generation = 0, load_id = 0, gc_stopped = false }
	end
	return registry[query]
end

--- Also asks the host, so only call it from the main loop (`vim.schedule` callbacks), never from a
--- source callback (there, check `s.aborted` and `s.load_id` only): it can run in a fast event and
--- the host may call API functions that forbid those.
---@param s Beast.Finder.Pipeline.Match.State
---@param host Beast.Finder.Host
---@return boolean
local function stale(s, host)
	return s.aborted or not host.alive()
end

---@param s Beast.Finder.Pipeline.Match.State
local function restart_gc(s)
	if s.gc_stopped then
		s.gc_stopped = false
		collectgarbage("restart")
	end
end

--- Show the source's count label (when it has one) now that the list is settled.
---@param query Beast.Finder.Query
---@param host Beast.Finder.Host
local function update_count(query, host)
	local source = query.source
	if source.count then
		host.count(source.count(query.items, query.total))
	end
end

--- A scorer that fails says nothing by itself: log why, tell the user, and stop waiting for it.
---@param task vim.async.Task
---@param query Beast.Finder.Query
---@param host Beast.Finder.Host
---@param s Beast.Finder.Pipeline.Match.State
---@param generation integer the run `task` belongs to
local function watch(task, query, host, s, generation)
	task:on_complete(function(err)
		-- `close()` ends a task with "closed". This can run in a fast event.
		-- stylua: ignore
		if not err or err == "closed" then return end
		local trace = task:traceback(tostring(err))
		vim.schedule(function()
			log.error("scoring failed", { err = trace })
			-- stylua: ignore
			if stale(s, host) or generation ~= s.generation then return end
			query.matching = false
			host.render()
			Toast("Search failed, see the log", vim.log.levels.ERROR, { title = "Finder" })
		end)
	end)
end

--- Re-score all cached items against the current pattern.
--- Aborts any previous scorer to avoid stale work consuming CPU. Never disturbs a load in
--- progress: if items are still arriving, the end of the load re-runs `run` (or renders the full
--- empty-pattern list), so the final result is correct even when a keystroke lands mid-load.
---@param query Beast.Finder.Query
---@param host Beast.Finder.Host
function M.run(query, host)
	local s = get(query)
	if s.matcher_task then
		s.matcher_task:close()
	end
	s.generation = s.generation + 1
	local generation = s.generation
	query.matching = true
	s.matcher_task = matcher.run(query.items, query.filter, config.matcher, function(matched, match_state)
		-- An aborted scorer can still deliver an answer it had already queued.
		-- stylua: ignore
		if stale(s, host) or generation ~= s.generation then return end
		query.matched = matched
		-- Progressive partials carry no state; only the final answer ends the run.
		if match_state then
			s.match_state = match_state
			query.total = match_state.total
			query.matching = false
			if not query.loading then
				update_count(query, host)
			end
		end
		host.render()
	end, s.match_state, query.limit)
	watch(s.matcher_task, query, host, s, generation)
end

--- Load items from the source (sync or async), then score.
---@param query Beast.Finder.Query
---@param host Beast.Finder.Host
function M.start(query, host)
	local source = query.source
	if not source then
		Toast("This search has no source", vim.log.levels.ERROR, { title = "Finder" })
		return
	end

	local s = get(query)

	if not source.async then
		-- Synchronous sources (buffers, help_tags, colorschemes)
		query.items = source.get(query.filter) or {}
		M.run(query, host)
		return
	end

	-- A non-empty `items` here means the caller already fetched the full
	-- result set (finder/preflight.lua, when it found more than one
	-- result) - skip re-querying the source and go straight to scoring.
	local preloaded = #query.items > 0
	local items = query.items
	query.loading = not preloaded
	s.load_id = s.load_id + 1
	local load_id = s.load_id

	local capacity = query.limit
	local topk = TopK(capacity, source.keep_order)
	local count = 0
	local done = false
	local redraw_pending = false
	local redrawn_at = 0

	--- One more item of this load: it takes part in the unfiltered list.
	---@param item Beast.Finder.Item
	local function take(item)
		count = count + 1
		item.score = 1
		item.positions = nil
		if count <= capacity then
			topk:push(item)
		end
	end

	--- Show what has arrived. With a pattern typed meanwhile, the scorer owns `matched`: items that
	--- merely arrived have not been scored and must not replace its answer.
	local function redraw()
		redraw_pending = false
		-- stylua: ignore
		if done or stale(s, host) or s.load_id ~= load_id or query.filter.pattern ~= "" then return end
		query.matched = topk:sorted()
		query.total = count
		redrawn_at = vim.uv.hrtime()
		host.render()
	end

	--- Redraw now, or once the current frame is over. May run in a fast event.
	local function request_redraw()
		-- stylua: ignore
		if redraw_pending or query.filter.pattern ~= "" then return end
		redraw_pending = true
		local wait = REDRAW_MS - (vim.uv.hrtime() - redrawn_at) / 1e6
		if wait > 0 then
			vim.defer_fn(redraw, math.ceil(wait))
		else
			vim.schedule(redraw)
		end
	end

	--- The source has delivered everything. May run in a fast event.
	local function finish()
		done = true
		if query.filter.pattern == "" then
			query.matched = topk:sorted()
			query.total = count
		else
			-- Scores so far only cover the items that had arrived: the final pass below completes them,
			-- and a partial answer the scorer already queued must not be mistaken for it.
			query.matching = true
			s.generation = s.generation + 1
		end
		query.loading = false

		vim.schedule(function()
			-- stylua: ignore
			if stale(s, host) or s.load_id ~= load_id then return end
			host.render()
			if not preloaded then
				host.busy(false)
				restart_gc(s)
			end
			-- A title that depends on what was found ("Files Changed (12)") is known now.
			if query.source.title then
				host.title(query.source.title(query.filter, query.items))
			end
			if query.filter.pattern ~= "" then
				M.run(query, host)
			else
				update_count(query, host)
			end
		end)
	end

	if preloaded then
		for _, item in ipairs(items) do
			take(item)
		end
		finish()
		return
	end

	host.busy(true)
	collectgarbage("stop")
	s.gc_stopped = true

	-- Items arrive via the callback, `nil` last.
	source.get(query.filter, function(item)
		-- stylua: ignore
		if done or s.aborted or s.load_id ~= load_id then return end
		if item == nil then
			finish()
			return
		end
		items[#items + 1] = item
		take(item)
		request_redraw()
	end)
end

--- Throw the loaded items away and load them again (the source's data changed).
---@param query Beast.Finder.Query
---@param host Beast.Finder.Host
function M.reload(query, host)
	local s = get(query)
	if s.matcher_task then
		s.matcher_task:close()
		s.matcher_task = nil
	end
	restart_gc(s)
	-- An answer the scorer already queued must not land on the new items.
	s.generation = s.generation + 1
	query.items = {}
	query.matched = {}
	query.total = 0
	query.matching = false
	s.match_state = nil
	-- A source that was asked before may keep delivering; `start` bumps `load_id`, so its callback drops everything.
	M.start(query, host)
end

--- Every item that matches the current pattern (not only the best `limit` shown), or nil
--- while the items are still loading or being scored.
---@param query Beast.Finder.Query
---@return Beast.Finder.Item[]?
function M.matches(query)
	-- stylua: ignore
	if query.loading or query.matching then return nil end
	if query.filter.pattern == "" then
		return query.items
	end
	local s = registry[query]
	local state = s and s.match_state
	-- stylua: ignore
	if not state or state.pattern ~= query.filter.pattern then return nil end
	local out = {}
	for _, item in ipairs(query.items) do
		if (state.scores[item.idx] or 0) > 0 then
			out[#out + 1] = item
		end
	end
	return out
end

--- Abort all running tasks for this query.
---@param query Beast.Finder.Query
function M.abort(query)
	local s = registry[query]
	-- stylua: ignore
	if not s then return end
	s.aborted = true
	s.generation = s.generation + 1
	if s.matcher_task then
		s.matcher_task:close()
		s.matcher_task = nil
	end
	-- `loading` / `matching` stay as they were: a query aborted mid-work never reports a (partial) result set.
	restart_gc(s)
	registry[query] = nil
end

return M
