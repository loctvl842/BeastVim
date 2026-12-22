-- Stage / unstage / reset hunk actions.
--
-- All three are entry points called from keymaps; they coordinate
-- patch.lua (pure builder), apply.lua (async git apply), and the diff
-- pipeline in init.lua (post-apply refresh).
--
-- Toggle semantics for stage_hunk (matches gitsigns):
--   1. If there's an UNSTAGED hunk under the cursor → stage it.
--   2. Else if there's a STAGED hunk under the cursor → unstage it.
--   3. Else → no-op (notify "no hunk").
--
-- reset_hunk is buffer-local: it rewrites the buffer back to the index
-- version of the hunk's lines. No git command needed.

local api = vim.api

local apply_mod = require("beast.libs.git.apply")
local hunks_mod = require("beast.libs.git.hunks")
local patch = require("beast.libs.git.patch")
local notice = require("beast.libs.git.notice")
local repo = require("beast.libs.git.repo")

local log = Log.get("git")

local M = {}

--- Re-run the diff pipeline after a successful index mutation; the base text
--- changed so we need a fresh fetch.
---
--- NOTE: This is the single emit site for `User BeastGitIndexChanged`. It
--- fires after every successful stage/unstage/reset-range apply (the three
--- entry points _stage, _unstage, stage_hunk_range all funnel through here).
--- Consumers that need to react to index movement (explorer git status,
--- statusline counters, etc.) should subscribe to that User event. Event
--- `data` carries `{ buf = <bufnr>, file = <absolute path or ""> }`.
---@param buf integer
---@param event string log message: "hunk staged" | "hunk unstaged"
---@param n integer hunks applied
local function refresh_base_after_apply(buf, event, n)
	log.info(event, { buf = buf, path = api.nvim_buf_get_name(buf), n = n })
	-- Delegate via the public scheduler; avoids a circular require with init.lua.
	require("beast.libs.git").refresh(buf, { base = true, head = false })
	pcall(api.nvim_exec_autocmds, "User", {
		pattern = "BeastGitIndexChanged",
		data = { buf = buf, file = api.nvim_buf_get_name(buf) },
	})
end

--- Run an action that needs `path_data`. If `path_data` is nil the file is
--- untracked — we mark it intent-to-add, refresh path_data, then retry once.
---@param buf integer
---@param st Beast.Git.BufState
---@param run fun(st: Beast.Git.BufState)
local function with_path_data(buf, st, run)
	if st.path_data then
		return run(st)
	end
	repo.intent_to_add(st.ctx, function(ok, err)
		if not ok then
			notice.fail(
				vim.log.levels.ERROR,
				"Intent-to-add failed: " .. err,
				"intent-to-add failed",
				{ err = err, path = st.ctx.relpath }
			)
			return
		end
		repo.get_path_data(st.ctx, function(data)
			if not data then
				notice.fail(
					vim.log.levels.ERROR,
					"Path data still missing after intent-to-add",
					"path data missing",
					{ path = st.ctx.relpath }
				)
				return
			end
			if not api.nvim_buf_is_valid(buf) then
				return
			end
			st.path_data = data
			-- base stays "" — intent-to-add writes the empty blob, so the
			-- index content didn't change. No need to refetch.
			run(st)
		end)
	end)
end

---@param text string
---@return string[]
local function split_lines(text)
	-- vim.split with plain=true is the documented way; trailing newline produces
	-- an empty entry we strip so line counts match nvim_buf_get_lines.
	local lines = vim.split(text, "\n", { plain = true })
	if lines[#lines] == "" then
		lines[#lines] = nil
	end
	return lines
end

---@param buf integer
---@return Beast.Git.BufState?
local function get_state(buf)
	return require("beast.libs.git")._get_state(buf)
end

local visual_range = require("beast.libs.git.visual").range

-- =========================================================================
-- stage_hunk — toggle (unstaged → stage; staged → unstage)
-- =========================================================================

--- Stage the hunk under cursor (toggle: a second call on a staged hunk
--- unstages). When invoked from a visual-mode mapping, stages every
--- unstaged hunk whose buffer footprint intersects the selection (toggle
--- does not apply in range mode — gitsigns parity).
---@param buf integer?
---@param lnum integer?
function M.stage_hunk(buf, lnum)
	buf = buf or api.nvim_get_current_buf()
	local vs, ve = visual_range()
	if vs then
		return M.stage_hunk_range(buf, vs, ve)
	end
	lnum = lnum or api.nvim_win_get_cursor(0)[1]
	local st = get_state(buf)
	if not st then
		return notice.warn("Buffer not attached")
	end

	local unstaged_hunk = hunks_mod.find_at_buffer_line(st.hunks, lnum)
	if unstaged_hunk then
		return M._stage(buf, st, unstaged_hunk)
	end

	local staged_hunk = hunks_mod.find_staged_at_buffer_line(st.staged_hunks, st.hunks, lnum)
	if staged_hunk then
		return M._unstage(buf, st, staged_hunk)
	end

	notice.info("No hunk under cursor")
end

---@param buf integer?
---@param lnum integer?
function M.unstage_hunk(buf, lnum)
	buf = buf or api.nvim_get_current_buf()
	lnum = lnum or api.nvim_win_get_cursor(0)[1]
	local st = get_state(buf)
	if not st then
		return notice.warn("Buffer not attached")
	end
	local staged_hunk = hunks_mod.find_staged_at_buffer_line(st.staged_hunks, st.hunks, lnum)
	if not staged_hunk then
		return notice.info("No staged hunk under cursor")
	end
	M._unstage(buf, st, staged_hunk)
end

---@param buf integer
---@param st Beast.Git.BufState
---@param hunk Beast.Git.RawHunk Unstaged hunk (a_*=index, b_*=buffer)
function M._stage(buf, st, hunk)
	with_path_data(buf, st, function(state_with_pd)
		local buf_lines = api.nvim_buf_get_lines(buf, 0, -1, false)
		local ref_lines = split_lines(state_with_pd.base)
		local lines = patch.format(ref_lines, buf_lines, { hunk }, state_with_pd.path_data)
		apply_mod.apply(state_with_pd.ctx, lines, false, function(ok, err)
			if not ok then
				return notice.fail(
					vim.log.levels.ERROR,
					"Stage failed: " .. err,
					"stage failed",
					{ err = err, path = st.ctx.relpath }
				)
			end
			refresh_base_after_apply(buf, "hunk staged", 1)
		end)
	end)
end

---@param buf integer
---@param st Beast.Git.BufState
---@param hunk Beast.Git.RawHunk Staged hunk (a_*=HEAD, b_*=index)
function M._unstage(buf, st, hunk)
	with_path_data(buf, st, function(state_with_pd)
		local ref_lines = split_lines(state_with_pd.head)
		local target_lines = split_lines(state_with_pd.base)
		local lines = patch.format(ref_lines, target_lines, { hunk }, state_with_pd.path_data)
		apply_mod.apply(state_with_pd.ctx, lines, true, function(ok, err)
			if not ok then
				return notice.fail(
					vim.log.levels.ERROR,
					"Unstage failed: " .. err,
					"unstage failed",
					{ err = err, path = st.ctx.relpath }
				)
			end
			refresh_base_after_apply(buf, "hunk unstaged", 1)
		end)
	end)
end

-- =========================================================================
-- reset_hunk — rewrite buffer lines from index
-- =========================================================================

--- Reset the unstaged hunk under cursor (rewrites buffer lines from index).
--- When invoked from a visual-mode mapping, resets every unstaged hunk
--- whose buffer footprint intersects the selection.
---@param buf integer?
---@param lnum integer?
function M.reset_hunk(buf, lnum)
	buf = buf or api.nvim_get_current_buf()
	local vs, ve = visual_range()
	if vs then
		return M.reset_hunk_range(buf, vs, ve)
	end
	lnum = lnum or api.nvim_win_get_cursor(0)[1]
	local st = get_state(buf)
	if not st then
		return notice.warn("Buffer not attached")
	end
	local hunk = hunks_mod.find_at_buffer_line(st.hunks, lnum)
	if not hunk then
		return notice.info("No hunk under cursor")
	end

	local base_lines = split_lines(st.base)
	local replacement = {}
	for i = hunk.a_start, hunk.a_start + hunk.a_count - 1 do
		replacement[#replacement + 1] = base_lines[i] or ""
	end

	-- Buffer-edit range in 0-based exclusive form.
	local start_row, end_row
	if hunk.type == "add" then
		-- Pure add: delete the inserted buffer lines.
		start_row = hunk.b_start - 1
		end_row = hunk.b_start - 1 + hunk.b_count
	elseif hunk.type == "delete" then
		-- Pure delete: insert base lines back. b_start=0 means insert above line 1.
		start_row = hunk.b_start
		end_row = hunk.b_start
	else -- change
		start_row = hunk.b_start - 1
		end_row = hunk.b_start - 1 + hunk.b_count
	end

	api.nvim_buf_set_lines(buf, start_row, end_row, false, replacement)
	log.info("hunk reset", { buf = buf, path = api.nvim_buf_get_name(buf), n = 1 })
end

-- =========================================================================
-- Range variants — operate on every hunk intersecting [s, e]
-- =========================================================================
--
-- Whole-hunk inclusion: any unstaged hunk whose buffer footprint touches
-- the range gets staged/reset in full. Matches gitsigns default. Partial-
-- line staging within a single hunk is a follow-up.

---@param buf integer?
---@param s integer
---@param e integer
function M.stage_hunk_range(buf, s, e)
	buf = buf or api.nvim_get_current_buf()
	local st = get_state(buf)
	if not st then
		return notice.warn("Buffer not attached")
	end
	local selected = hunks_mod.find_in_range(st.hunks, s, e)
	if #selected == 0 then
		return notice.info("No hunks in selection")
	end
	with_path_data(buf, st, function(state_with_pd)
		local buf_lines = api.nvim_buf_get_lines(buf, 0, -1, false)
		local ref_lines = split_lines(state_with_pd.base)
		local lines = patch.format(ref_lines, buf_lines, selected, state_with_pd.path_data)
		apply_mod.apply(state_with_pd.ctx, lines, false, function(ok, err)
			if not ok then
				return notice.fail(
					vim.log.levels.ERROR,
					"Stage range failed: " .. err,
					"stage range failed",
					{ err = err, path = st.ctx.relpath }
				)
			end
			refresh_base_after_apply(buf, "hunk staged", #selected)
		end)
	end)
end

---@param buf integer?
---@param s integer
---@param e integer
function M.reset_hunk_range(buf, s, e)
	buf = buf or api.nvim_get_current_buf()
	local st = get_state(buf)
	if not st then
		return notice.warn("Buffer not attached")
	end
	local selected = hunks_mod.find_in_range(st.hunks, s, e)
	if #selected == 0 then
		return notice.info("No hunks in selection")
	end

	-- Sort by b_start descending so the buffer rewrites later in the file
	-- happen first; earlier rewrites then can't invalidate later indices.
	table.sort(selected, function(a, b)
		return a.b_start > b.b_start
	end)

	local base_lines = split_lines(st.base)
	for _, hunk in ipairs(selected) do
		local replacement = {}
		for i = hunk.a_start, hunk.a_start + hunk.a_count - 1 do
			replacement[#replacement + 1] = base_lines[i] or ""
		end
		local start_row, end_row
		if hunk.type == "add" then
			start_row = hunk.b_start - 1
			end_row = hunk.b_start - 1 + hunk.b_count
		elseif hunk.type == "delete" then
			start_row = hunk.b_start
			end_row = hunk.b_start
		else
			start_row = hunk.b_start - 1
			end_row = hunk.b_start - 1 + hunk.b_count
		end
		api.nvim_buf_set_lines(buf, start_row, end_row, false, replacement)
	end
	log.info("hunk reset", { buf = buf, path = api.nvim_buf_get_name(buf), n = #selected })
end

return M
