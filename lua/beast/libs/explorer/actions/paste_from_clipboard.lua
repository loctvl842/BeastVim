local clipboard = require("beast.libs.explorer.clipboard")
local config = require("beast.libs.explorer.config")
local git = require("beast.libs.explorer.git")
local ops = require("beast.libs.explorer.ops")
local prompt = require("beast.libs.explorer.prompt")
local state = require("beast.libs.explorer.state")
local ui = require("beast.libs.explorer.ui")

local uv = vim.uv

local log = Log.get("explorer")

local M = setmetatable({}, {
	__call = function(t, ...)
		return t.run(...)
	end,
})

-- =============================================================================
-- Planning helpers
-- =============================================================================

---@alias PasteMode "copy"|"cut"

---@class Beast.Explorer.PastePlan
---@field src_path string
---@field dest_path string
---@field dest_dir string
---@field name string
---@field mode PasteMode

---@param src_path string
---@param dest_dir string
---@param mode PasteMode
---@param override_name string?
---@return Beast.Explorer.PastePlan
local function make_plan(src_path, dest_dir, mode, override_name)
	local name = override_name or vim.fn.fnamemodify(src_path, ":t")
	return {
		src_path = src_path,
		dest_path = dest_dir .. "/" .. name,
		dest_dir = dest_dir,
		name = name,
		mode = mode,
	}
end

---@param path string
---@return boolean
local function path_exists(path)
	return uv.fs_stat(path) ~= nil
end

-- =============================================================================
-- Session
-- =============================================================================

---@class Beast.Explorer.PasteSession
---@field paths string[]
---@field mode PasteMode
---@field dest_dir_node Beast.Explorer.Node
---@field failed string[]  paths whose copy or move failed: they stay on the clipboard
local PasteSession = setmetatable({}, {
	__call = function(t, ...)
		return t:new(...)
	end,
})
PasteSession.__index = PasteSession

---@param opts { paths: string[], mode: PasteMode, dest_dir_node: Beast.Explorer.Node }
---@return Beast.Explorer.PasteSession
function PasteSession:new(opts)
	return setmetatable({
		paths = vim.deepcopy(opts.paths),
		mode = opts.mode,
		dest_dir_node = opts.dest_dir_node,
		failed = {},
	}, self)
end

function PasteSession:start()
	self:step()
end

function PasteSession:finish()
	-- Failures were already reported by the operation, and `_remove_from_clipboard` kept them marked
	-- so the paste can be retried. Nothing failed: nothing is left on the clipboard.
	if #self.failed == 0 then
		clipboard.clear()
		state.clipboard = nil
	end
end

function PasteSession:_current_src_path()
	return self.paths[1]
end

---@param self Beast.Explorer.PasteSession
function PasteSession:_advance()
	table.remove(self.paths, 1)
	self:step()
end

--- Drops the current head off both the shared register and this session's
--- local render cache, keeping them in lockstep as the paste consumes paths
--- one at a time (self.paths hasn't had its own head removed yet at this
--- point — that's `_advance`'s job).
function PasteSession:_remove_from_clipboard()
	-- Failed paths stay marked (for a retry), ahead of what is still to be pasted.
	local remaining = vim.list_extend({}, self.failed)
	for i = 2, #self.paths do
		remaining[#remaining + 1] = self.paths[i]
	end

	if #remaining == 0 then
		clipboard.clear()
		state.clipboard = nil
	else
		clipboard.write(remaining, self.mode)
		state.clipboard = { paths = remaining, mode = self.mode }
	end

	ui.render()
end

function PasteSession:_rename(src_path, new_name)
	local plan = make_plan(src_path, self.dest_dir_node.path, self.mode, new_name)
	if path_exists(plan.dest_path) then
		Toast("Already exists: " .. new_name, vim.log.levels.WARN, { title = "Explorer" })
		return false
	end

	self:apply_plan(plan)
	return true
end

function PasteSession:step()
	local src_path = self:_current_src_path()
	if not src_path then
		self:finish()
		return
	end

	local plan = make_plan(src_path, self.dest_dir_node.path, self.mode)
	if path_exists(plan.dest_path) then
		self:show_conflict_prompt(plan)
		return
	end

	self:apply_plan(plan)
end

function PasteSession:show_conflict_prompt(plan)
	local src_path = plan.src_path
	local name = plan.name
	local dest_dir_node = self.dest_dir_node

	---@param new_name string
	local function on_confirm(new_name)
		local new_plan = make_plan(src_path, self.dest_dir_node.path, self.mode, new_name)
		if path_exists(new_plan.dest_path) then
			Toast("Already exists: " .. new_name, vim.log.levels.WARN, { title = "Explorer" })
			return false
		end

		-- callback to continue to the next path
		return function()
			self:apply_plan(new_plan)
		end
	end

	local function on_cancel()
		self:_remove_from_clipboard()
		self:_advance()
	end

	prompt.inline(dest_dir_node, dest_dir_node, on_confirm, on_cancel, name)
end

--- Copy and move run inside an `ops` task: they await their processes.
---@param src_path string
---@param dest_path string
---@return boolean ok
---@return string? err
local function copy_path(src_path, dest_path)
	local r = ops.system({ "cp", "-r", "--", src_path, dest_path })
	if r.code ~= 0 then
		return false, vim.trim(r.stderr or "")
	end
	return true, nil
end

--- Cross-device move: copy, then remove the original.
---@param src_path string
---@param dest_path string
---@return boolean ok
---@return string? err
local function move_by_copy(src_path, dest_path)
	local copied, copy_err = copy_path(src_path, dest_path)
	if not copied then
		return false, copy_err
	end

	local r = ops.system({ "rm", "-rf", "--", src_path })
	if r.code ~= 0 then
		return false, "copied, but the original could not be removed: " .. vim.trim(r.stderr or "")
	end

	return true, nil
end

---@param plan Beast.Explorer.PastePlan
---@return boolean ok
---@return string? err
local function execute_plan(plan)
	if plan.mode == "cut" then
		return move_by_copy(plan.src_path, plan.dest_path)
	end
	return copy_path(plan.src_path, plan.dest_path)
end

---@param plan Beast.Explorer.PastePlan
---@param res Beast.Explorer.OpResult
function PasteSession:_on_plan_done(plan, res)
	local alive = state.tree ~= nil and state.view ~= nil and state.view:is_valid()

	if alive then
		-- Show what is really on disk, also after a failure or a cancel (a copy may be partial).
		if plan.mode == "cut" then
			state.tree:refresh(vim.fs.dirname(plan.src_path))
		end
		state.tree:refresh(self.dest_dir_node.path)
	end
	git.schedule_refresh()

	if res.ok then
		self:_remove_from_clipboard()
	elseif not res.cancelled then
		table.insert(self.failed, plan.src_path)
		self:_remove_from_clipboard()
	end

	-- A cancel ends the paste, the clipboard keeps what was not done. A closed explorer cannot show
	-- the prompts of the next steps.
	if res.cancelled or not alive then
		if alive then
			ui.render()
		end
		return
	end

	ui.render(function()
		if res.ok then
			ui.focus_path(plan.dest_path)
		end
		self:_advance()
	end)
end

---@param plan Beast.Explorer.PastePlan
function PasteSession:apply_plan(plan)
	local cut = plan.mode == "cut"

	-- A move on the same disk is a rename: instant, so no background operation and no notice.
	if cut and uv.fs_rename(plan.src_path, plan.dest_path) then
		self:_on_plan_done(plan, { ok = true, cancelled = false })
		return
	end

	local what = ('"%s"'):format(plan.name)
	local noun = cut and "Move" or "Copy"

	ops.start({
		name = "paste",
		label = (cut and "Moving %s" or "Copying %s"):format(what),
		done = (cut and "Moved %s" or "Copied %s"):format(what),
		fail = ("%s failed: %s"):format(noun, what),
		cancelled = ("%s of %s cancelled"):format(noun, what),
		work = function()
			return execute_plan(plan)
		end,
		on_done = function(res)
			self:_on_plan_done(plan, res)
		end,
	})
end

-- --------------------------------------------------------------------------
-- Entrypoint helpers
-- --------------------------------------------------------------------------

---@return Beast.Explorer.Node?
local function resolve_destination_dir_node()
	local node = state.current_node({ show_hidden = config.show_hidden })
  -- stylua: ignore
	if not node then return nil end

  -- stylua: ignore
	if node.dir then return node end

	return state.tree.nodes[node.parent or vim.fs.dirname(node.path)]
end

---@param dest_dir_node Beast.Explorer.Node
---@param cb fun()
local function ensure_destination_open(dest_dir_node, cb)
	if dest_dir_node.dir and dest_dir_node.open then
		state.tree:open(dest_dir_node.path)
		ui.render(cb)
		return
	end
	cb()
end

function M.run()
  -- stylua: ignore
  if not ops.available() then return end

	local clip = clipboard.read()
	if not clip then
		Toast("Clipboard is empty", vim.log.levels.INFO, { title = "Explorer" })
		return
	end
	state.clipboard = clip

	local dest_dir_node = resolve_destination_dir_node()

  -- stylua: ignore
	if not dest_dir_node then return end

	---@type Beast.Explorer.PasteSession
	local session = PasteSession({
		paths = clip.paths,
		mode = clip.mode,
		dest_dir_node = dest_dir_node,
	})

	ensure_destination_open(dest_dir_node, function()
		session:start()
	end)
end

return M
