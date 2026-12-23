--- What differs between the code hosts the finder reads from (GitHub, GitLab). The shared sources, the
--- preview and the chains ask here instead of naming a host; an item without `provider` is GitHub's.

---@class Beast.Finder.Forge
local M = {}

local async = vim.async
local log = Log.get("finder")

local MODULE = { github = "beast.libs.finder.source.gh.api", gitlab = "beast.libs.finder.source.gl.api" }
local NAME = { github = "GitHub", gitlab = "GitLab" }

local AUTH_TIMEOUT_MS = 5000

---@param item { provider?: string }
---@return string
local function provider(item)
	return item.provider or "github"
end

--- The API module that reads for this item.
---@param item { provider?: string }
---@return Beast.Finder.Gh.Api
function M.api(item)
	return require(MODULE[provider(item)])
end

--- "GitHub" / "GitLab", for the messages shown to the user.
---@param item { provider?: string }
---@return string
function M.name(item)
	return NAME[provider(item)]
end

--- How the item is numbered in the host's own words: "#30", "!412".
---@param item { ref?: string, number: integer }
---@return string
function M.ref(item)
	return item.ref or ("#" .. item.number)
end

--- What the host calls a change request ("PR" / "MR").
---@param item { provider?: string }
---@return string
function M.review(item)
	return provider(item) == "gitlab" and "MR" or "PR"
end

--- What the host calls the place a change request lives in ("Repo" / "Project").
---@param item { provider?: string }
---@return string
function M.project(item)
	return provider(item) == "gitlab" and "Project" or "Repo"
end

--- Run the command that asks a host's CLI whether you are logged in, and wait for it. Blocks the editor,
--- so it gives up after 5 seconds; CTRL-C while waiting raises "interrupted" (0.13) and cancels it.
---@param cmd string[]
---@param name string "GitHub" or "GitLab", for the message
---@return vim.SystemCompleted? res nil when cancelled or timed out
---@return string? err why it timed out; nil when the user cancelled
function M.wait_auth(cmd, name)
	local ok, res = pcall(function()
		return vim.system(cmd, { text = true }):wait(AUTH_TIMEOUT_MS)
	end)
	if not ok then
		if tostring(res):find("interrupted", 1, true) then
			return nil
		end
		error(res, 0)
	end
	if res.code == 124 then
		return nil, name .. " did not answer in time"
	end
	return res
end

--- Run a command inside a task and wait for it without blocking the editor. Closing the task stops it.
---@param cmd string[]
---@param opts? vim.SystemOpts
---@return vim.SystemCompleted
function M.exec(cmd, opts)
	local res = async.await(3, vim.system, cmd, vim.tbl_extend("keep", opts or {}, { text = true })) --[[@as vim.SystemCompleted]]
	-- `vim.system` answers in a fast event, where API calls are forbidden: go back to the main loop.
	async.await(1, vim.schedule)
	return res
end

---@class Beast.Finder.Request: vim.async.Closable a running request: `close()` stops it and everything it started, and does nothing once it has answered

local FAILED = "Something went wrong asking %s."
local LOOK_AT_LOG = "Details are in :Beast log finder"

--- Run `fn` (straight-line code that calls `forge.exec`) as a task and hand its result to `cb` on the main
--- loop. A closed request never calls `cb`. An error raised inside `fn` is logged with its whole text and
--- handed over as `fail(message)` (an error result with the message and a hint row, by default), because an
--- error in a detached task is otherwise silent. Closing a request that has already answered does nothing, so a callback may close it.
---@generic R
---@param name string "GitHub", "GitLab" or "git": who was being asked, for the message and the log
---@param fn fun(): R
---@param cb fun(result: R)
---@param fail? fun(message: string): R
---@return Beast.Finder.Request
function M.start(name, fn, cb, fail)
	local finished = false
	local started = false -- `async.run` has returned the task: from here on the caller holds the handle
	local task = async.run(function()
		local ok, result = xpcall(fn, function(err)
			return debug.traceback(tostring(err), 2)
		end)
		-- A request that ended without suspending would answer before the caller got its handle (and a callback
		-- that clears the handle would be overwritten by the assignment): answer on the next loop turn instead.
		if not started then
			async.await(1, vim.schedule)
		end
		-- a close request surfaces as an error of `fn`: it is neither an answer nor a failure
		if not async.is_closing() then
			if not ok then
				log.error("request failed", { src = name, err = result })
				local message = FAILED:format(name)
				if fail then
					result = fail(message .. " " .. LOOK_AT_LOG)
				else
					result = { error = { kind = "other", message = message, hint = LOOK_AT_LOG } }
				end
			end
			finished = true
			local cb_ok, cb_err = pcall(cb, result)
			if not cb_ok then
				-- a bug in the callback must stay as visible as it was in `vim.schedule`
				vim.schedule(function()
					error(cb_err, 0)
				end)
			end
		end
		---@diagnostic disable-next-line: return-type-mismatch -- LuaLS cannot infer the variadic result of `async.run`
		return finished -- the task's own result: whether the request answered
	end)
	started = true
	return {
		close = function(_, on_close)
			if not finished then
				task:close(on_close)
			elseif on_close then
				on_close()
			end
		end,
	}
end

return M
