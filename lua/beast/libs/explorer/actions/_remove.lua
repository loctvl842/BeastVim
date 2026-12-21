-- Pieces shared by delete and trash: which nodes a (visual) selection removes, and what the
-- windows of a removed file show instead.
local state = require("beast.libs.explorer.state")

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

return M
