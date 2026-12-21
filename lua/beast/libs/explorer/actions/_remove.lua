-- Pieces shared by delete and trash: which nodes a (visual) selection removes, the background
-- operation that removes them, and what the windows of a removed file show instead.
local git = require("beast.libs.explorer.git")
local ops = require("beast.libs.explorer.ops")
local state = require("beast.libs.explorer.state")
local ui = require("beast.libs.explorer.ui")

local M = {}

---@param target_buf integer
---@param exclude integer[]
---@return integer?
local function find_fallback_buffer(target_buf, exclude)
	exclude = exclude or {}

	local excluded = {
		[target_buf] = true,
	}
	for _, bufnr in ipairs(exclude) do
		excluded[bufnr] = true
	end

	-- Prefer alternate buffer first.
	local alt = vim.fn.bufnr("#")
	if alt > 0 and not excluded[alt] and vim.fn.buflisted(alt) == 1 and vim.api.nvim_buf_is_valid(alt) then
		return alt
	end

	-- Then most recently used listed buffer.
	local infos = vim.fn.getbufinfo({ buflisted = 1 })
	table.sort(infos, function(a, b)
		return (a.lastused or 0) > (b.lastused or 0)
	end)

	for _, info in ipairs(infos) do
		local bufnr = info.bufnr
		if not excluded[bufnr] and vim.api.nvim_buf_is_valid(bufnr) then
			return bufnr
		end
	end

	return nil
end

--- Move every window showing `target_buf` to another buffer.
---@param target_buf integer
---@return integer? fallback_buf
function M.fallback_from_deleted_buffer(target_buf)
	if target_buf <= 0 or not vim.api.nvim_buf_is_valid(target_buf) then
		return
	end

	local fallback = find_fallback_buffer(target_buf, {
		state.view and state.view.buf or -1,
	})

	for _, win in ipairs(vim.api.nvim_list_wins()) do
		if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == target_buf then
			if fallback and vim.api.nvim_buf_is_valid(fallback) then
				pcall(vim.api.nvim_win_set_buf, win, fallback)
			else
				-- No usable previous buffer: create an empty one in that window.
				local new_buf = vim.api.nvim_create_buf(true, false)
				pcall(vim.api.nvim_win_set_buf, win, new_buf)
			end
		end
	end

	return fallback
end

--- Nodes under the visual selection, minus those inside another selected directory (removing the
--- parent already removes them, so including them would double-remove).
---@param flat_opts Beast.Explorer.FlatOpts
---@return Beast.Explorer.Node[]
function M.visual_nodes(flat_opts)
	vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "x", false)
	local start_line = vim.fn.line("'<")
	local end_line = vim.fn.line("'>")
	local flat = state.tree:flat(flat_opts)
	local selected = {}
	for line = start_line, end_line do
		local idx = line - 1 -- row 1 = header; nodes[1] = line 2
		if idx >= 1 and flat[idx] and flat[idx].depth ~= -1 then
			table.insert(selected, flat[idx])
		end
	end

	local nodes = {}
	for _, node in ipairs(selected) do
		local redundant = false
		for _, other in ipairs(selected) do
			local rel = other.dir and vim.fs.relpath(other.path, node.path)
			if other ~= node and rel and rel ~= "." then
				redundant = true
				break
			end
		end
		if not redundant then
			table.insert(nodes, node)
		end
	end
	return nodes
end

local function focus_explorer()
	if state.view and state.view:is_valid() then
		pcall(vim.api.nvim_set_current_win, state.view.win)
	end
end

M.focus_explorer = focus_explorer

---@param nodes Beast.Explorer.Node[]
---@param removed Beast.Explorer.Node[]
local function finish(nodes, removed)
	local fallback_buf
	for _, node in ipairs(removed) do
		local target_buf = vim.fn.bufnr(node.path)
		if target_buf > 0 and vim.api.nvim_buf_is_valid(target_buf) then
			fallback_buf = M.fallback_from_deleted_buffer(target_buf) or fallback_buf
			-- Wipe the buffer so it doesn't linger in memory
			pcall(vim.api.nvim_buf_delete, target_buf, { force = true })
		end
	end

	-- The explorer may have been closed while the operation ran: a reopen builds a fresh tree.
	if not (state.tree and state.view and state.view:is_valid()) then
		return
	end

	-- Refresh the parents of everything we touched, also the nodes that failed or were cancelled
	-- (they may be partly removed).
	local refreshed = {}
	for _, node in ipairs(nodes) do
		if node.parent and not refreshed[node.parent] then
			refreshed[node.parent] = true
			state.tree:refresh(node.parent)
		end
	end
	git.schedule_refresh()

	local fallback_path = fallback_buf and vim.api.nvim_buf_get_name(fallback_buf) or nil
	if fallback_path and fallback_path ~= "" then
		pcall(ui.focus_path, fallback_path)
	end
	ui.render(focus_explorer)
end

---@class Beast.Explorer.RemoveSpec
---@field name string  log name
---@field gerund string  "Deleting"
---@field past string  "Deleted"
---@field noun string  "Delete" (failure and cancel headline)
---@field remove fun(path: string): boolean, string?  runs in the task, awaits its process

--- Remove `nodes` in the background as one operation. A node that fails does not stop the others.
---@param nodes Beast.Explorer.Node[]
---@param spec Beast.Explorer.RemoveSpec
function M.run(nodes, spec)
	local what = #nodes == 1 and ('"%s"'):format(nodes[1].name) or ("%d items"):format(#nodes)
	local removed, errors = {}, {}

	ops.start({
		name = spec.name,
		label = ("%s %s"):format(spec.gerund, what),
		done = ("%s %s"):format(spec.past, what),
		fail = ("%s failed: %s"):format(spec.noun, what),
		cancelled = ("%s of %s cancelled"):format(spec.noun, what),
		work = function()
			for _, node in ipairs(nodes) do
				local ok, err = spec.remove(node.path)
				if ok then
					removed[#removed + 1] = node
				else
					errors[#errors + 1] = ("%s: %s"):format(node.name, err or "failed")
				end
			end
			return #errors == 0, table.concat(errors, "\n")
		end,
		on_done = function()
			finish(nodes, removed)
		end,
	})
end

return M
