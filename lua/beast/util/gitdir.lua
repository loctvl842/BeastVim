-- Git directory discovery, shared by every lib that needs the real git dir of a folder.
--
-- A normal checkout has `<root>/.git` as a directory. A linked worktree and a submodule have
-- `<root>/.git` as a FILE holding `gitdir: <path>` (absolute for a worktree, usually relative for
-- a submodule); the real git dir, with the `index` and `HEAD` that `git add`, `commit` and
-- `switch` rewrite, lives where that path points.
--
-- Synchronous on purpose (a few `stat` calls, no process): the statusline and watcher setup
-- cannot wait for `git rev-parse`.

local uv = vim.uv

---@class beast.util.gitdir
local M = {}

---@class Beast.Util.GitDir
---@field root string   Folder that holds `.git`
---@field git_dir string  Absolute path of the real git directory

--- The real git dir `<dir>/.git` stands for, or nil when it is not one.
---@param dir string
---@return string?
local function git_dir_of(dir)
	local dotgit = vim.fs.joinpath(dir, ".git")
	local stat = uv.fs_stat(dotgit)
	if not stat then
		return nil
	end

	local git_dir ---@type string?
	if stat.type == "directory" then
		git_dir = dotgit
	elseif stat.type == "file" then
		local f = io.open(dotgit)
		if not f then
			return nil
		end
		local line = f:read("*l")
		f:close()
		local target = line and line:match("^gitdir:%s*(.-)%s*$")
		if not target or target == "" then
			return nil
		end
		-- A relative target is relative to the folder that holds the `.git` file.
		local absolute = vim.startswith(target, "/") or target:match("^%a:[/\\]")
		git_dir = uv.fs_realpath(absolute and target or vim.fs.joinpath(dir, target))
	end

	-- A dangling worktree or a stray `.git` file has no HEAD: not a git dir.
	if git_dir and uv.fs_stat(vim.fs.joinpath(git_dir, "HEAD")) then
		return git_dir
	end
	return nil
end

--- Find the git repository that holds `dir`: the nearest folder upward with a usable `.git`.
--- Not cached: callers on a hot path keep their own memo.
---@param dir string  Any folder inside the repository
---@return Beast.Util.GitDir?
function M.find(dir)
	if not dir or dir == "" then
		return nil
	end
	local d = vim.fs.normalize(dir)
	while true do
		local git_dir = git_dir_of(d)
		if git_dir then
			return { root = d, git_dir = git_dir }
		end
		local parent = vim.fs.dirname(d)
		if not parent or parent == d then
			return nil
		end
		d = parent
	end
end

return M
