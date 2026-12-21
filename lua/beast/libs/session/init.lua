local Config = require("beast.libs.session.config")

local uv = vim.uv or vim.loop

local M = {}

---@type Beast.Lib.Meta
M.meta = { name = "session", description = "Auto-saves and restores the editor session per project directory and git branch" }

local function project_dir()
	local ok, dir = pcall(function()
		return Util.root()
	end)
	if ok and dir then
		return dir
	end
	return vim.fn.getcwd()
end

---@param s string
---@return string
local function encode(s)
	return (s:gsub("[\\/:]+", "%%"))
end

---@return string
local function plain_path()
	return Config.dir .. encode(project_dir()) .. ".vim"
end

--- Branch name from `.git/HEAD` (no process spawn: this runs on the startup
--- path). `.git` is a file in worktrees and submodules, holding `gitdir: <path>`.
---@return string?
local function head_branch()
	local stat = uv.fs_stat(".git")
	if not stat then
		return nil
	end
	local dir = ".git"
	if stat.type == "file" then
		dir = (vim.fn.readfile(".git", "", 1)[1] or ""):match("^gitdir:%s*(.+)$")
		if not dir then
			return nil
		end
	end
	local head = vim.fn.readfile(dir .. "/HEAD", "", 1)[1]
	return head and head:match("^ref: refs/heads/(.+)$")
end

--- Current git branch, or nil if not in a git repo, on main/master, on a
--- detached HEAD, or branch detection fails.
---@return string?
local function branch_name()
	local branch = head_branch()
	if not branch or branch == "main" or branch == "master" then
		return nil
	end
	return branch
end

---@return string?
local function branch_path()
	local branch = branch_name()
	if not branch then
		return nil
	end
	return Config.dir .. encode(project_dir()) .. "%%" .. encode(branch) .. ".vim"
end

---@return boolean
local function has_real_buffer()
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= "" then
			return true
		end
	end
	return false
end

--- Whether a session was sourced through `M.load()` in this run.
local loaded = false

--- A layout not worth overwriting a saved session with: one tab, at most one
--- real-file window and at most one listed real buffer. The explorer is a
--- `nofile` buffer, so it never counts.
---@return boolean
local function is_trivial()
	if #vim.api.nvim_list_tabpages() > 1 then
		return false
	end
	local function is_file(buf)
		return vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= ""
	end
	local wins = 0
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if vim.api.nvim_win_get_config(win).relative == "" and is_file(vim.api.nvim_win_get_buf(win)) then
			wins = wins + 1
		end
	end
	local bufs = 0
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.bo[buf].buflisted and is_file(buf) then
			bufs = bufs + 1
		end
	end
	return wins <= 1 and bufs <= 1
end

---@param vim_path string  path to a `.vim` session file (plain or branch identity)
---@return string
local function explorer_sidecar_path(vim_path)
	return (vim_path:gsub("%.vim$", ".explorer.json"))
end

---@param vim_path string
---@return string
local function visibility_sidecar_path(vim_path)
	return (vim_path:gsub("%.vim$", ".visibility.json"))
end

--- Snapshot the explorer's root, expanded folders, and focus, then close its
--- window so `:mksession` never has to capture the synthetic explorer buffer.
--- Returns nil when the explorer wasn't open.
---@return { root: string, open_dirs: string[], focus: "explorer"|"main" }?
local function capture_explorer_state()
	local explorer_state = require("beast.libs.explorer.state")
	if not (explorer_state.view and explorer_state.view:is_valid() and explorer_state.tree) then
		return nil
	end

	local root = explorer_state.tree.root.path
	local open_dirs = {}
	for path, node in pairs(explorer_state.tree.nodes) do
		if node.dir and node.open and path ~= root then
			open_dirs[#open_dirs + 1] = path
		end
	end
	table.sort(open_dirs)

	local focus = (vim.api.nvim_get_current_win() == explorer_state.view.win) and "explorer" or "main"

	-- The explorer can be the last window (it quits nvim once the final file
	-- window closes); closing it then raises E444 and leaves a hit-enter prompt.
	local others = vim.tbl_filter(function(w)
		return w ~= explorer_state.view.win and vim.api.nvim_win_get_config(w).relative == ""
	end, vim.api.nvim_tabpage_list_wins(0))
	if #others > 0 then
		require("beast.libs.explorer").close()
	end

	return { root = root, open_dirs = open_dirs, focus = focus }
end

--- Write the persistent session for this project. `snapshot` is the explorer
--- state captured by the caller (capturing closes the explorer, so it can only
--- happen once per exit).
---@param snapshot? { root: string, open_dirs: string[], focus: "explorer"|"main" }
local function persist(snapshot)
	if not has_real_buffer() then
		return
	end
	local target = branch_path() or plain_path()
	-- A quick visit must not replace a richer saved session.
	if not loaded and is_trivial() and uv.fs_stat(target) then
		return
	end
	vim.cmd("mksession! " .. vim.fn.fnameescape(target))
	local visibility = require("beast.visibility")
	vim.fn.writefile({ vim.json.encode({ hidden = visibility.hidden, gitignored = visibility.gitignored }) }, visibility_sidecar_path(target))
	local sidecar = explorer_sidecar_path(target)
	if snapshot then
		vim.fn.writefile({ vim.json.encode(snapshot) }, sidecar)
	else
		vim.fn.delete(sidecar)
	end
end

--- Keyed by cwd (not project root): the restarted process starts in the cwd the
--- old one has when it quits, before any buffer exists for `Util.root()` to
--- resolve from. That is the current buffer's `:bcd` when it has one, so the
--- writer passes `getcwd()`; the new process has no buffer yet, so readers use
--- the global directory (the default).
---@param dir? string
---@return string
local function restart_sidecar_path(dir)
	return Config.dir .. encode(dir or vim.fn.getcwd(-1, -1)) .. ".restart.json"
end

local function save()
	persist(capture_explorer_state())
end

--- `:restart` restores layout itself but cannot rebuild the explorer, so hand
--- the explorer and visibility state to the next process through a sidecar
--- that never mixes with the persistent session's files.
local function on_leave()
	local snapshot = capture_explorer_state()
	if vim.v.exitreason == "restart" then
		local visibility = require("beast.visibility")
		vim.fn.writefile({
			vim.json.encode({
				explorer = snapshot,
				visibility = { hidden = visibility.hidden, gitignored = visibility.gitignored },
			}),
		}, restart_sidecar_path(vim.fn.getcwd()))
	end
	persist(snapshot)
end

M.save = save

local configured = false

--- Idempotent: the first call wins, later calls are no-ops.
---@param opts? Beast.Session.Config
function M.setup(opts)
	if configured then
		return
	end
	configured = true
	Config.setup(opts)
	vim.fn.mkdir(Config.dir, "p")
	local group = vim.api.nvim_create_augroup("BeastSession", { clear = true })
	vim.api.nvim_create_autocmd("VimLeavePre", { group = group, callback = on_leave })

	if vim.v.startreason == "restart" then
		-- `:restart` re-sources its own session right after VimEnter, so setup has to
		-- be listening by then (the caller must not defer it on a restart).
		-- `nested`: the restore moves focus, and the explorer hides or shows the cursor
		-- from WinEnter/WinLeave, which a non-nested autocmd does not trigger.
		vim.api.nvim_create_autocmd("SessionLoadPost", {
			group = group,
			once = true,
			nested = true,
			callback = function()
				M.restore_restart()
			end,
		})
	else
		-- A crash mid-restart would leave a stale sidecar for a later restart to pick up.
		vim.fn.delete(restart_sidecar_path())
	end
end

--- Restore the hidden/gitignored visibility flags saved by a prior save().
--- Silently does nothing when there's no sidecar or it fails to decode.
---@param snapshot? table  `{ hidden?: boolean, gitignored?: boolean }`
local function apply_visibility(snapshot)
	if type(snapshot) ~= "table" then
		return
	end
	local visibility = require("beast.visibility")
	for _, key in ipairs({ "hidden", "gitignored" }) do
		if type(snapshot[key]) == "boolean" then
			visibility.set(key, snapshot[key])
		end
	end
end

--- Decode a one-line JSON sidecar; nil when missing or malformed.
---@param path string
---@return table?
local function read_json(path)
	if vim.fn.filereadable(path) ~= 1 then
		return nil
	end
	local ok, data = pcall(vim.json.decode, vim.fn.readfile(path)[1])
	return ok and type(data) == "table" and data or nil
end

---@param vim_path string  the `.vim` session file that was just sourced
local function restore_visibility_state(vim_path)
	apply_visibility(read_json(visibility_sidecar_path(vim_path)))
end

--- Reopen the explorer from a snapshot written by a prior save(): same root,
--- same expanded folders, same focus. Silently does nothing when the snapshot
--- is missing or its root no longer exists on disk.
---@param snapshot? table
local function apply_explorer(snapshot)
	if type(snapshot) ~= "table" or vim.fn.isdirectory(snapshot.root) ~= 1 then
		return
	end

	-- The rest of the session already restored fine by this point; an
	-- unexpected error rebuilding the explorer should degrade to "explorer
	-- didn't come back" rather than surface as an uncaught error.
	pcall(function()
		require("beast.libs.explorer").open(snapshot.root, { restore = true })

		local explorer_state = require("beast.libs.explorer.state")
		for _, dir in ipairs(snapshot.open_dirs or {}) do
			if vim.fn.isdirectory(dir) == 1 then
				explorer_state.tree:open(dir)
			end
		end
		require("beast.libs.explorer.ui").render()

		if snapshot.focus == "main" and explorer_state.source_win then
			pcall(vim.api.nvim_set_current_win, explorer_state.source_win)
		end
	end)
end

---@param vim_path string  the `.vim` session file that was just sourced
local function restore_explorer_state(vim_path)
	apply_explorer(read_json(explorer_sidecar_path(vim_path)))
end

--- Restore what `:restart` cannot: explorer and visibility flags, read from the
--- restart sidecar, which is deleted once consumed.
function M.restore_restart()
	local path = restart_sidecar_path()
	local snapshot = read_json(path)
	vim.fn.delete(path)
	if snapshot then
		apply_visibility(snapshot.visibility)
		apply_explorer(snapshot.explorer)
	end
end

--- Load the session for the current directory + git branch, falling back to
--- the plain directory session if no branch-specific one exists. No-op if
--- neither exists.
function M.load()
	local bp = branch_path()
	local file = (bp and vim.fn.filereadable(bp) == 1) and bp or plain_path()
	if vim.fn.filereadable(file) == 1 then
		vim.cmd("silent! source " .. vim.fn.fnameescape(file))
		loaded = true
		restore_visibility_state(file)
		restore_explorer_state(file)
	end
end

--- Whether a session exists for the current directory + git branch (or the
--- plain directory session, as a fallback).
---@return boolean
function M.exists()
	local bp = branch_path()
	if bp and vim.fn.filereadable(bp) == 1 then
		return true
	end
	return vim.fn.filereadable(plain_path()) == 1
end

return M
