-- One filesystem operation (copy, move, delete, trash) at a time, run off the main loop.
--
-- `start` runs `work` in a vim.async task, so awaited `vim.system` calls never block the editor.
-- A slow operation shows a sticky progress Toast (quick ones never do), and `cancel` closes the task,
-- which stops the running process. `on_done` always runs once on the main loop, also after a failure
-- or a cancel, so the caller can refresh the tree to what is really on disk.
local state = require("beast.libs.explorer.state")

local log = Log.get("explorer")

local M = {}

local FRAMES = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
local SHOW_DELAY = 300 -- ms before the progress toast appears
local FRAME_MS = 100

---@class Beast.Explorer.OpResult
---@field ok boolean
---@field err? string
---@field cancelled boolean

---@class Beast.Explorer.Op
---@field task table  vim.async task
---@field label string
---@field cancelled boolean
---@field quiet? boolean  quitting: no toast, no on_done
---@field record? table  progress toast, once shown
---@field timer? uv.uv_timer_t

---@class Beast.Explorer.OpSpec
---@field name string  log name: "delete", "paste", ...
---@field label string  progress text, e.g. `Deleting "src"`
---@field done string  success text, shown only when the progress toast was shown
---@field fail string  failure headline, the reason follows on the next line
---@field cancelled string  text for a cancel
---@field work fun(): boolean, string?  runs in the task; use `M.system`
---@field on_done fun(result: Beast.Explorer.OpResult)

--- Await a process. Only valid inside `work`.
---@param cmd string[]
---@return vim.SystemCompleted
function M.system(cmd)
	local r = vim.async.await(3, vim.system, cmd, {})
	return r --[[@as vim.SystemCompleted]]
end

--- False, with a notice, while an operation runs. Ask before prompting the user for the next one.
---@return boolean
function M.available()
	if state.op then
		Toast("Another operation is running. Wait or cancel it with <Esc><Esc>.", vim.log.levels.WARN, { title = "Explorer" })
		return false
	end
	return true
end

---@param op Beast.Explorer.Op
local function stop_timer(op)
	if op.timer then
		op.timer:stop()
		op.timer:close()
		op.timer = nil
	end
end

---@param op Beast.Explorer.Op
local function paint(op)
	if op.cancelled then
		return
	end
	local frame = FRAMES[math.floor(vim.uv.hrtime() / 1e6 / FRAME_MS) % #FRAMES + 1]
	local msg = ("%s %s ...\n  <Esc><Esc> to cancel"):format(frame, op.label)
	if op.record then
		op.record.message = msg
		Toast.update(op.record)
	else
		op.record = Toast(msg, vim.log.levels.INFO, { title = "Explorer", timeout = false, merge = false })
	end
end

--- Run `spec.work` in the background. Refuses (returns false) while another operation runs.
---@param spec Beast.Explorer.OpSpec
---@return boolean started
function M.start(spec)
	if not M.available() then
		return false
	end

	---@type Beast.Explorer.Op
	local op = { label = spec.label, cancelled = false }
	state.op = op
	log.info("operation started", { name = spec.name })

	op.timer = vim.uv.new_timer()
	op.timer:start(
		SHOW_DELAY,
		FRAME_MS,
		vim.schedule_wrap(function()
			if state.op == op then
				paint(op)
			end
		end)
	)

	op.task = vim.async.run(function()
		local ok, err = spec.work()
		return { ok = ok, err = err }
	end)

	op.task:on_complete(function(task_err, result)
		vim.schedule(function()
			stop_timer(op)
			if op.quiet then
				return
			end
			local shown = op.record ~= nil
			if op.record and op.record.id then
				Toast.dismiss_id(op.record.id)
			end

			---@type Beast.Explorer.OpResult
			local res = { ok = false, cancelled = op.cancelled }
			if task_err and not op.cancelled then
				res.err = tostring(task_err)
			elseif result then
				res.ok = result.ok and not op.cancelled
				res.err = result.err
			end

			state.op = nil

			if res.cancelled then
				log.info("operation cancelled", { name = spec.name })
				Toast(spec.cancelled .. "\nA partial result may remain", vim.log.levels.WARN, { title = "Explorer" })
			elseif not res.ok then
				log.error("operation failed", { name = spec.name, err = res.err })
				Toast(spec.fail .. "\n" .. (res.err or ""), vim.log.levels.ERROR, { title = "Explorer" })
			else
				log.info("operation done", { name = spec.name })
				if shown then
					Toast(spec.done, vim.log.levels.INFO, { title = "Explorer" })
				end
			end

			spec.on_done(res)
		end)
	end)

	return true
end

--- Cancel the running operation, if any. Its `on_done` still runs, with `cancelled = true`.
---@return boolean cancelled
function M.cancel()
	local op = state.op
	if not op or op.cancelled then
		return false
	end
	op.cancelled = true
	op.task:close()
	return true
end

--- Quit cleanup: stop the process. `quiet` skips the result toast and `on_done`: the editor is going away.
function M.stop()
	local op = state.op
	if op then
		op.cancelled = true
		op.quiet = true
		stop_timer(op)
		op.task:close()
	end
end

-- The explorer's own autocmds go away when it closes, but an operation outlives that: stop it on quit.
vim.api.nvim_create_autocmd("VimLeavePre", {
	group = vim.api.nvim_create_augroup("BeastExplorerOps", { clear = true }),
	callback = M.stop,
})

return M
