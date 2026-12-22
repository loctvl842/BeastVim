--- Match highlights for the finder list + preview buffers.
---
--- Implementation note: highlights are stamped via a `nvim_set_decoration_provider`
--- (`on_win` + `on_line`) using ephemeral extmarks, so we only pay for rows
--- actually being drawn. The previous implementation looped the whole preview
--- buffer (could be 1000s of lines for grep) on every keystroke and stamped a
--- non-ephemeral extmark per match — that's gone now.
---
--- Callers (`apply_list`, `apply_preview`) only update per-buffer state; the
--- redraw is what produces the highlights.

local M = {}

local MATCH_NS = vim.api.nvim_create_namespace("beast-finder-match")
local CURRENT_NS = vim.api.nvim_create_namespace("beast-finder-current-match")
local RANGE_NS = vim.api.nvim_create_namespace("beast-finder-lsp-range")

-- =========================================================================
-- Per-buffer state
-- =========================================================================

---@class Beast.Finder.MatchHL.ListState
---@field ranges_by_row table<integer, {[1]: integer, [2]: integer}[]>  0-indexed buf_row → {start_col, end_col}[]

---@class Beast.Finder.MatchHL.PreviewState
---@field terms string[]  lowercased substrings to highlight (plain, no patterns)
---@field hl_group? string highlight group (defaults to `BeastFinderPreviewMatch`)

---@type table<integer, Beast.Finder.MatchHL.ListState>
local list_state = {}
---@type table<integer, Beast.Finder.MatchHL.PreviewState>
local preview_state = {}

-- =========================================================================
-- Helpers
-- =========================================================================

--- Merge adjacent 1-based positions into 0-indexed {start_col, end_col} ranges
---@param positions integer[] sorted 1-based byte indices
---@return {[1]: integer, [2]: integer}[] ranges 0-indexed
local function positions_to_ranges(positions)
	if not positions or #positions == 0 then
		return {}
	end
	local ranges = {}
	local start = positions[1]
	local prev = positions[1]
	for i = 2, #positions do
		local p = positions[i]
		if p == prev + 1 then
			prev = p
		else
			ranges[#ranges + 1] = { start - 1, prev }
			start = p
			prev = p
		end
	end
	ranges[#ranges + 1] = { start - 1, prev }
	return ranges
end

--- Join touching 0-indexed {start_col, end_col} ranges (input sorted by start).
---@param ranges {[1]: integer, [2]: integer}[]
---@return {[1]: integer, [2]: integer}[]
local function merge_ranges(ranges)
	local out = {}
	for _, r in ipairs(ranges) do
		local last = out[#out]
		if last and r[1] <= last[2] then
			last[2] = math.max(last[2], r[2])
		else
			out[#out + 1] = { r[1], r[2] }
		end
	end
	return out
end

--- Compute {buf_row → ranges} for the visible item slice. Mirrors the
--- offset arithmetic of the old `apply_list` body verbatim.
---@param items Beast.Finder.Item[]
---@param format_fn fun(item: Beast.Finder.Item): Beast.Finder.Highlight[]
---@param from integer 1-based first visible item
---@param to integer 1-based last visible item
---@param stride integer buffer rows per item (2 when a separator slot sits above each item)
---@return table<integer, {[1]: integer, [2]: integer}[]>
local function compute_list_ranges(items, format_fn, from, to, stride)
	local ranges_by_row = {}
	local root = Util.root() -- cwd of items that carry none, read once for the whole slice
	for i = from, to do
		local item = items[i]
		if not item or not item.positions or #item.positions == 0 then
			goto continue
		end

		local highlights = format_fn(item)
		local item_text = item.text or ""
		local cwd = item.cwd or root
		-- Positions index `item.text`; a part's `src` indexes the path relative to cwd.
		local strip = item_text:sub(1, #cwd) == cwd and #cwd + 1 or 0
		local sorted_pos = {}
		for _, p in ipairs(item.positions) do
			sorted_pos[#sorted_pos + 1] = p
		end
		table.sort(sorted_pos)

		local rendered_len = 0
		local has_src = false
		for _, h in ipairs(highlights) do
			if not h.right_align then
				rendered_len = rendered_len + #h.text
			end
			has_src = has_src or h.src ~= nil
		end

		local row_ranges = {}
		if has_src then
			-- Rows made of parts that show pieces of the path (file rows): map each position to the part holding it.
			local positions = {}
			for _, p in ipairs(sorted_pos) do
				positions[#positions + 1] = p - strip
			end
			local col = 0
			for _, h in ipairs(highlights) do
				if not h.right_align then
					if h.src then
						for _, p in ipairs(positions) do
							if p >= h.src[1] and p <= h.src[2] then
								local c = col + (p - h.src[1])
								row_ranges[#row_ranges + 1] = { c, c + 1 }
							end
						end
					end
					col = col + #h.text
				end
			end
			row_ranges = merge_ranges(row_ranges)
		else
			local rendered_parts = {}
			for _, h in ipairs(highlights) do
				if not h.right_align then
					rendered_parts[#rendered_parts + 1] = h.text
				end
			end
			local rendered = table.concat(rendered_parts)
			local rel_text = item_text
			if strip > 0 then
				rel_text = rel_text:sub(strip + 1)
			end
			local offset = rendered:find(rel_text, 1, true)
			offset = offset and offset - 1 or 1
			for _, range in ipairs(positions_to_ranges(sorted_pos)) do
				local start_col = range[1] + offset
				local end_col = range[2] + offset
				if start_col < rendered_len and end_col <= rendered_len then
					row_ranges[#row_ranges + 1] = { start_col, end_col }
				end
			end
		end

		-- With stride 2 each item has a separator slot above it, so its row is the second of the pair.
		local buf_row = (i - from) * stride + (stride - 1)
		if #row_ranges > 0 then
			ranges_by_row[buf_row] = row_ranges
		end

		::continue::
	end
	return ranges_by_row
end

-- =========================================================================
-- Decoration provider — stamps ephemeral extmarks only for visible rows
-- =========================================================================

local installed = false
local function install_provider()
	-- stylua: ignore
	if installed then return end
	installed = true

	vim.api.nvim_set_decoration_provider(MATCH_NS, {
		-- Cheap predicate: skip windows whose buffer we don't manage.
		on_win = function(_, _, buf)
			return list_state[buf] ~= nil or preview_state[buf] ~= nil
		end,

		on_line = function(_, _, buf, row)
			local lst = list_state[buf]
			if lst then
				local row_ranges = lst.ranges_by_row[row]
				if row_ranges ~= nil then
					for i = 1, #row_ranges do
						local r = row_ranges[i]
						vim.api.nvim_buf_set_extmark(buf, MATCH_NS, row, r[1], {
							end_col = r[2],
							hl_group = "BeastFinderListMatch",
							ephemeral = true,
							priority = 5000,
						})
					end
				end
			end

			local prv = preview_state[buf]
			if prv then
				local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
				-- stylua: ignore
				if line == nil or line == "" then return end
				local lower = line:lower()
				local terms = prv.terms
				local hl_group = prv.hl_group or "BeastFinderPreviewMatch"
				for ti = 1, #terms do
					local term = terms[ti]
					local start = 1
					while true do
						local s, e = lower:find(term, start, true)
						-- stylua: ignore
						if not s then break end
						vim.api.nvim_buf_set_extmark(buf, MATCH_NS, row, s - 1, {
							end_col = e,
							hl_group = hl_group,
							ephemeral = true,
							priority = 5000,
						})
						start = s + 1
					end
				end
			end
		end,
	})

	-- Clean up state when buffers go away so we don't leak entries indexed
	-- by stale buffer handles (handles are reused by Neovim).
	vim.api.nvim_create_autocmd({ "BufWipeout", "BufDelete" }, {
		group = vim.api.nvim_create_augroup("BeastFinderMatchHL", { clear = true }),
		callback = function(args)
			list_state[args.buf] = nil
			preview_state[args.buf] = nil
		end,
	})
end

-- =========================================================================
-- Public API
-- =========================================================================

--- The match ranges drawn for the list `buf`, by 0-indexed buffer row (for tests).
---@param buf integer
---@return table<integer, {[1]: integer, [2]: integer}[]>
function M.list_ranges(buf)
	return list_state[buf] and list_state[buf].ranges_by_row or {}
end

--- Apply fuzzy match highlights to the list buffer using item.positions.
--- Only processes items in the visible range [from, to] (1-based into items).
--- Buffer rows are offset so that `from` maps to buffer row 0.
---@param buf integer buffer handle
---@param items Beast.Finder.Item[] matched items (with .positions field)
---@param format_fn fun(item: Beast.Finder.Item): Beast.Finder.Highlight[]
---@param from integer 1-based first visible item index
---@param to integer 1-based last visible item index
---@param stride? integer buffer rows per item (default 1)
function M.apply_list(buf, items, format_fn, from, to, stride)
	install_provider()
	from = from or 1
	to = to or #items
	list_state[buf] = { ranges_by_row = compute_list_ranges(items, format_fn, from, to, stride or 1) }
end

--- Apply substring match highlights to the preview buffer.
--- `match_text` is the exact literal grep reported it matched for the selected
--- item, so highlighting works for regex/escaped queries (e.g. `require\(`
--- matches `require(`) without re-deriving anything from the raw query.
--- Every case-insensitive occurrence of the literal on visible lines is
--- highlighted; when `current_pos` ({lnum, col}; lnum 1-based, col 0-based byte)
--- is provided, the match covering that column uses `BeastFinderPreviewCurrentMatch`.
---@param buf integer buffer handle
---@param match_text? string literal text grep matched for the selected item
---@param current_pos? integer[]  {lnum, col} of the currently selected match
function M.apply_preview(buf, match_text, current_pos)
	install_provider()
	-- Always clear the previous current-match mark first.
	pcall(vim.api.nvim_buf_clear_namespace, buf, CURRENT_NS, 0, -1)

	if not match_text or match_text == "" then
		preview_state[buf] = nil
		return
	end

	local lowered = { match_text:lower() }
	preview_state[buf] = { terms = lowered }

	-- Stamp a persistent extmark over the match covering current_pos so that
	-- the highlight updates even when the preview buffer's content is
	-- unchanged (e.g. switching between two grep hits in the same file —
	-- ephemeral marks rely on dirty lines getting re-decorated).
	if not current_pos or not current_pos[1] then
		return
	end
	local row = current_pos[1] - 1
	local col = current_pos[2] or 0
	local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
	-- stylua: ignore
	if not line or line == "" then return end
	local lower = line:lower()
	-- Try to find the match covering current_pos; if the column is off (e.g.
	-- ugrep reports visual columns rather than byte offsets), fall back to the
	-- nearest match on the line, preferring the closest one.
	local best_s, best_e, best_dist
	for ti = 1, #lowered do
		local term = lowered[ti]
		local start = 1
		while true do
			local s, e = lower:find(term, start, true)
			-- stylua: ignore
			if not s then break end
			if col >= s - 1 and col < e then
				best_s, best_e = s, e
				best_dist = 0
				break
			end
			local dist = math.abs((s - 1) - col)
			if not best_dist or dist < best_dist then
				best_s, best_e, best_dist = s, e, dist
			end
			start = s + 1
		end
		if best_dist == 0 then
			break
		end
	end

	if best_s then
		pcall(vim.api.nvim_buf_set_extmark, buf, CURRENT_NS, row, best_s - 1, {
			end_col = best_e,
			hl_group = "BeastFinderPreviewCurrentMatch",
			priority = 5500,
		})
	end
end

--- Highlight an exact byte range in a buffer (typically a preview window
--- showing the file of an LSP reference). Positions follow the finder's
--- convention: `pos = {lnum (1-based), col (0-based byte)}`.
---
--- Replaces any previous LSP range mark in the buffer.
---@param buf integer
---@param pos integer[]|nil  {lnum, col}
---@param end_pos integer[]|nil  {end_lnum, end_col}
---@param hl_group? string defaults to `BeastFinderPreviewCurrentMatch`
function M.apply_lsp_range(buf, pos, end_pos, hl_group)
	pcall(vim.api.nvim_buf_clear_namespace, buf, RANGE_NS, 0, -1)
	if not pos or not pos[1] then
		return
	end
	local start_row = math.max(0, pos[1] - 1)
	local start_col = pos[2] or 0
	local end_row, end_col
	if end_pos and end_pos[1] then
		end_row = math.max(0, end_pos[1] - 1)
		end_col = end_pos[2] or start_col
	else
		end_row = start_row
		end_col = start_col + 1
	end
	-- Guard against ranges past EOL — set_extmark fails hard on those.
	pcall(vim.api.nvim_buf_set_extmark, buf, RANGE_NS, start_row, start_col, {
		end_row = end_row,
		end_col = end_col,
		hl_group = hl_group or "BeastFinderPreviewCurrentMatch",
		priority = 5500,
	})
end

--- Clear match highlights from a buffer.
---@param buf integer
function M.clear(buf)
	list_state[buf] = nil
	preview_state[buf] = nil
	pcall(vim.api.nvim_buf_clear_namespace, buf, CURRENT_NS, 0, -1)
	pcall(vim.api.nvim_buf_clear_namespace, buf, RANGE_NS, 0, -1)
end

--- Apply plain, case-insensitive substring highlights to any buffer using a
--- custom highlight group. Used for LSP-style symbol highlighting that should
--- coexist with both the list's fuzzy match positions and the preview window.
---
--- Pass `nil` or empty `terms` to clear.
---@param buf integer buffer handle
---@param terms string[]|nil substrings to highlight (plain)
---@param hl_group string highlight group to use
function M.apply_terms(buf, terms, hl_group)
	install_provider()
	if not terms or #terms == 0 then
		preview_state[buf] = nil
		return
	end
	local lowered = {}
	for i = 1, #terms do
		lowered[i] = terms[i]:lower()
	end
	preview_state[buf] = { terms = lowered, hl_group = hl_group }
end

return M
