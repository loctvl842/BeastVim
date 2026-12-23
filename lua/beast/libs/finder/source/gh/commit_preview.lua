--- What a commit looks like in the preview pane and in the buffer Enter opens: its message, the files it
--- changed and their diffs. The commit's files come from `gh api` (one request per commit, kept for the
--- session), so the pane draws the header at once and the rest when the request answers.
local diff = require("beast.libs.finder.ui.diff")
local forge = require("beast.libs.finder.source.forge")
local preview = require("beast.libs.finder.source.gh.preview")

---@class Beast.Finder.Gh.CommitPreview
local M = {}

--- Commits already fetched, by "repo@sha" (at most `MAX_CACHED`). A commit never changes, so nothing expires.
---@type table<string, Beast.Finder.Gh.CommitDetail>
local cache = {}
local cached = 0
local MAX_CACHED = 30
local MARK = "gh-commit:"

--- Forget the commits fetched so far (for tests: a commit never changes, so the cache is otherwise kept).
function M.reset()
	cache, cached = {}, 0
end

--- The repository a commit belongs to: its pull request's, else the directory of the local repository.
---@param item Beast.Finder.Item a commit item
---@return string
function M.repo(item)
	return item.pr and item.pr.repo or item.cwd
end

---@param item Beast.Finder.Item a commit item
---@return string
local function key(item)
	return M.repo(item) .. "@" .. (item.base and item.base .. ".." or "") .. item.sha
end

--- The commit's detail: from the cache at once (returns nil), else after a request (returns its handle).
---@param item Beast.Finder.Item a commit item (`sha`, and `pr` for a pull request's commit or `cwd` for a local one); a branch item with `base` gives what the branch changed since `base`
---@param cb fun(result: Beast.Finder.Gh.CommitDetailResult)
---@return Beast.Finder.Gh.Handle?
function M.detail(item, cb)
	local hit = cache[key(item)]
	if hit then
		cb({ detail = hit })
		return nil
	end
	local function answer(result)
		if result.detail then
			-- Patches can be large: when the cache is full it starts over instead of growing.
			if cached >= MAX_CACHED then
				cache, cached = {}, 0
			end
			cache[key(item)] = result.detail
			cached = cached + 1
		end
		cb(result)
	end
	if item.pr then
		return forge.api(item.pr).commit(item.pr, item.sha, answer)
	end
	local log = require("beast.libs.finder.source.git.log")
	if item.base then
		return log.diff(item.cwd, item.base, item.sha, answer)
	end
	return log.show(item.cwd, item.sha, answer)
end

--- What a commit shows: the lines up to and including the file list, then its files (each followed by its
--- diff). `detail` is nil while the request is running, `failure` the reason when it failed.
---@param item Beast.Finder.Item a commit item
---@param detail? Beast.Finder.Gh.CommitDetail
---@param failure? string
---@return string[] lines, Beast.Finder.Gh.File[] files
local function parts(item, detail, failure)
	local lines = {
		item.sha,
		("%s  %s"):format(item.author, preview.reltime(item.date)),
		"",
	}
	for line in (item.body:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
		lines[#lines + 1] = line
	end
	while lines[#lines] == "" do
		lines[#lines] = nil
	end
	lines[#lines + 1] = ""
	if failure then
		lines[#lines + 1] = "Could not load the files: " .. failure
	elseif not detail then
		lines[#lines + 1] = "Loading the files..."
	elseif #detail.files == 0 then
		lines[#lines + 1] = "(this commit changes no files)"
	else
		lines[#lines + 1] = ("%d files changed%s"):format(#detail.files, detail.truncated and " (partial)" or "")
		for _, file in ipairs(detail.files) do
			lines[#lines + 1] = diff.summary(file, file.path)
		end
		return lines, detail.files
	end
	return lines, {}
end

--- The text of a commit: header, message, file list and each file's diff.
---@param item Beast.Finder.Item a commit item
---@param detail? Beast.Finder.Gh.CommitDetail
---@param failure? string
---@return string[]
function M.build(item, detail, failure)
	local lines, files = parts(item, detail, failure)
	for _, file in ipairs(files) do
		lines[#lines + 1] = ""
		lines[#lines + 1] = "━━ " .. file.path
		vim.list_extend(lines, diff.raw_lines(file))
	end
	return lines
end

--- The same, as rows for the diff renderer: each file's diff is drawn as in Files Changed.
---@param item Beast.Finder.Item a commit item
---@param detail? Beast.Finder.Gh.CommitDetail
---@param failure? string
---@return Beast.View.DiffRow[]
function M.rows(item, detail, failure)
	local lines, files = parts(item, detail, failure)
	local rows = vim.tbl_map(diff.plain, lines)
	for _, file in ipairs(files) do
		rows[#rows + 1] = diff.plain("")
		rows[#rows + 1] = diff.plain("━━ " .. file.path, "BeastViewDiffHead")
		vim.list_extend(rows, diff.rows(file))
	end
	return rows
end

---@class Beast.Finder.Gh.CommitPreviewState
---@field key? string commit shown (late answers for another one are dropped)
---@field proc? Beast.Finder.Gh.Handle
---@field req? table identity of the latest request
---@type table<Beast.Finder.PreviewView, Beast.Finder.Gh.CommitPreviewState>
local states = setmetatable({}, { __mode = "k" })

---@param view Beast.Finder.PreviewView
---@param item Beast.Finder.Item
---@param detail? Beast.Finder.Gh.CommitDetail
---@param failure? string
local function draw(view, item, detail, failure)
	-- stylua: ignore
	if not view:is_valid() then return end
	diff.draw(view, M.rows(item, detail, failure), (" %s  %s "):format(item.short, item.subject))
	-- The pane shows a commit, not a file of the working tree; the marker says which one.
	view.loaded_file = MARK .. key(item)
end

--- `source.preview` hook: draw the commit `item` in the preview pane.
---@param view Beast.Finder.PreviewView
---@param item? Beast.Finder.Item nil when the list is empty
function M.show(view, item)
	-- stylua: ignore
	if not view:is_valid() then return end
	local state = states[view] or {}
	states[view] = state
	if not item or item.message then
		state.key, state.req = nil, nil
		if state.proc then
			state.proc:close()
			state.proc = nil
		end
		return require("beast.libs.finder.ui.preview").clear(view)
	end
	-- The pane may have been used by another level since (a push or pop clears it): it shows this commit only
	-- when it still carries the commit's marker.
	-- stylua: ignore
	if state.key == key(item) and view.loaded_file == MARK .. key(item) then return end
	state.key = key(item)
	if state.proc then
		state.proc:close()
		state.proc = nil
	end

	local req = {}
	state.req = req
	local answered = false
	state.proc = M.detail(item, function(result)
		answered = true
		-- stylua: ignore
		if state.req ~= req or not view:is_valid() then return end
		state.proc = nil
		draw(view, item, result.detail, result.error and result.error.message)
		pcall(vim.api.nvim_win_set_cursor, view.win, { 1, 0 })
	end)
	-- Not in the cache: the header and message are known already.
	if not answered then
		draw(view, item)
		pcall(vim.api.nvim_win_set_cursor, view.win, { 1, 0 })
	end
end

--- True while the request for this pane's preview is running.
---@param view Beast.Finder.PreviewView
---@return boolean
function M.pending(view)
	local state = states[view]
	return state ~= nil and state.proc ~= nil
end
require("beast.libs.finder.ui.preview").on_pending(M.pending)

return M
