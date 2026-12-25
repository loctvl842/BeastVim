--- Is a plugin's remote reachable? One cancellable check per plugin, run in the background.
---
--- vim.pack.update() swallows fetch errors and fires no event when there is nothing to update, so the
--- dashboard asks the remote itself (`git ls-remote`) to tell "up to date" from "unreachable". The ask
--- takes about a second on a slow link, so it must never block the editor.
local async = vim.async

local M = {}

---@class Beast.Packer.Probe
---@field task vim.async.Task

local running = {} ---@type table<string, Beast.Packer.Probe>

--- Stop the check for `name`, if one runs. Its callback is not called.
---@param name string
function M.cancel(name)
	local entry = running[name]
	if entry then
		-- Forget it first: whatever the task does while closing is no longer reported.
		running[name] = nil
		entry.task:close()
	end
end

--- Stop every running check.
function M.cancel_all()
	for name in pairs(running) do
		M.cancel(name)
	end
end

--- Check `src` in the background. A check already running for `name` is replaced.
--- `on_done` runs on the main loop, once, unless the check is cancelled or replaced first.
---@param name string Plugin name (one check per name)
---@param src string Remote to ask
---@param on_done fun(reachable: boolean, err?: any) `err` is set when the check itself could not run (for example no git)
function M.start(name, src, on_done)
	M.cancel(name)
	local entry = {} ---@type Beast.Packer.Probe
	running[name] = entry
	---@async
	---@return nil
	local function check()
		local res = async.await(function(done)
			-- Returning the process lets Task:close() stop it: without it a cancel kills nothing.
			return vim.system({ "git", "ls-remote", "--exit-code", src }, { text = true }, done)
		end) --[[@as vim.SystemCompleted]]
		-- The process callback runs in a fast event, where most of the API (and Toast) is not allowed.
		async.await(vim.schedule)
		-- A cancelled or replaced task never gets here: vim.async drops the result a closing task is awaiting.
		running[name] = nil
		on_done(res.code == 0)
	end
	entry.task = async.run(check)
	entry.task:on_complete(function(err)
		-- A failure of the task itself (git missing, ...). A task closed by M.cancel is no longer in `running`.
		if err ~= nil and running[name] == entry then
			running[name] = nil
			vim.schedule(function()
				on_done(false, err)
			end)
		end
	end)
end

return M
