-- Remotes of a project and the hosting providers behind them.
--
--   parse(url)             → { host, slug } | nil
--   provider_of(host)      → "github" | "gitlab" | nil
--   list(root)             → Beast.Git.Remote[]   (cached per root)
--   remote(provider, root) → Beast.Git.Remote | nil   (`origin` preferred)
--   providers(root)        → string[]   (sorted, e.g. { "github", "gitlab" })
--   has_provider(name, root) → boolean
--   has_provider_async(name, root, cb)
--   invalidate(root?)      → drop one root (or all) from the cache
--
-- The first lookup for a root runs one `git config --get-regexp`, synchronously except in
-- `has_provider_async` (for startup, which must not wait on a process); the cache is dropped on FocusGained so a `git remote add` made in another
-- terminal shows up when focus returns.

local config = require("beast.libs.git.config")

local M = {}

---@class Beast.Git.Remote
---@field name string Remote name ("origin")
---@field url string
---@field host string
---@field slug string "owner/name" ("group/subgroup/name" on GitLab)
---@field provider? string "github"|"gitlab"|nil when the host is not a known provider

--- Substring of the host that identifies each provider (keeps GitHub Enterprise working).
local PROVIDERS = { "github", "gitlab" }

---@type table<string, Beast.Git.Remote[]>
local cache = {}
---@class Beast.Git.RemoteLookup A `git config` that is running for a root
---@field callbacks fun()[] Waiting for its answer
---@field stale? boolean Invalidated while running: its output may predate the change

---@type table<string, Beast.Git.RemoteLookup>
local waiting = {}
local watching = false

--- Parse a git remote URL (https, ssh://, scp-like) into host and "owner/name" (nested GitLab groups keep every segment).
---@param url string
---@return { host: string, slug: string }?
function M.parse(url)
	url = vim.trim(url)
	local host, path
	local rest = url:match("^%a[%w+.-]*://(.+)$")
	if rest then
		rest = rest:gsub("^[^/@]*@", "")
		host, path = rest:match("^([^/:]+):?%d*/(.+)$")
	else
		host, path = url:match("^[^@/]+@([^:/]+):(.+)$")
	end
	if not host then
		return nil
	end
	path = path:gsub("%.git$", ""):gsub("/+$", "")
	if not path:match("^[^/]+/.+$") then
		return nil
	end
	return { host = host, slug = path }
end

--- `config.remote.hosts` wins over the substring rule.
---@param host string
---@return string?
function M.provider_of(host)
	local mapped = config.remote.hosts[host]
	if mapped then
		return mapped
	end
	host = host:lower()
	for _, provider in ipairs(PROVIDERS) do
		if host:find(provider, 1, true) then
			return provider
		end
	end
end

---@param root? string
---@return string
local function resolve_root(root)
	return root or Util.root()
end

---@param root? string
function M.invalidate(root)
	for key, lookup in pairs(waiting) do
		if not root or key == root then
			lookup.stale = true
		end
	end
	if root then
		cache[root] = nil
	else
		cache = {}
	end
end

local function watch()
	if watching then
		return
	end
	watching = true
	vim.api.nvim_create_autocmd("FocusGained", {
		group = vim.api.nvim_create_augroup("BeastGitRemote", { clear = true }),
		callback = function()
			M.invalidate()
		end,
	})
end

---@param root string
---@return string[]
local function command(root)
	return { "git", "-C", root, "config", "--get-regexp", [[^remote\..*\.url$]] }
end

--- Parse the output of `command()` and cache it. Runs in a fast context for `has_provider_async`.
---@param root string
---@param res vim.SystemCompleted
---@return Beast.Git.Remote[]
local function store(root, res)
	local remotes = {} ---@type Beast.Git.Remote[]
	if res.code == 0 then
		for line in vim.gsplit(res.stdout or "", "\n", { plain = true }) do
			local name, url = line:match("^remote%.(.+)%.url (.+)$")
			local parsed = url and M.parse(url)
			if parsed then
				remotes[#remotes + 1] = {
					name = name,
					url = url,
					host = parsed.host,
					slug = parsed.slug,
					provider = M.provider_of(parsed.host),
				}
			end
		end
	end
	cache[root] = remotes
	return remotes
end

--- Run `git config` for `lookup`, again if it was invalidated meanwhile, then answer its callbacks.
---@param root string
---@param lookup Beast.Git.RemoteLookup
local function fetch(root, lookup)
	vim.system(command(root), { text = true }, function(res)
		if lookup.stale then
			lookup.stale = false
			return vim.schedule(function()
				fetch(root, lookup)
			end)
		end
		store(root, res)
		waiting[root] = nil
		for _, callback in ipairs(lookup.callbacks) do
			callback()
		end
	end)
end

--- Every remote of the project with a parsable URL, in git config order.
---@param root? string defaults to the current project root
---@return Beast.Git.Remote[]
function M.list(root)
	root = resolve_root(root)
	local hit = cache[root]
	if hit then
		return hit
	end
	watch()
	return store(root, vim.system(command(root), { text = true }):wait())
end

--- The remote hosted on `provider`; `origin` wins when several match.
---@param provider string
---@param root? string
---@return Beast.Git.Remote?
function M.remote(provider, root)
	local found ---@type Beast.Git.Remote?
	for _, r in ipairs(M.list(root)) do
		if r.provider == provider then
			if r.name == "origin" then
				return r
			end
			found = found or r
		end
	end
	return found
end

---@param root? string
---@return string[]
function M.providers(root)
	local seen, ret = {}, {}
	for _, r in ipairs(M.list(root)) do
		if r.provider and not seen[r.provider] then
			seen[r.provider] = true
			ret[#ret + 1] = r.provider
		end
	end
	table.sort(ret)
	return ret
end

---@param name string
---@param root? string
---@return boolean
function M.has_provider(name, root)
	return M.remote(name, root) ~= nil
end

--- `has_provider` without waiting for git. `cb` is called at once on a cache hit, else from the
--- process callback (a fast context). Calls for the same root share one process.
---@param name string
---@param root string?
---@param cb fun(ok: boolean)
function M.has_provider_async(name, root, cb)
	root = resolve_root(root)
	local function answer()
		cb(M.has_provider(name, root))
	end
	if cache[root] then
		return answer()
	end
	if waiting[root] then
		table.insert(waiting[root].callbacks, answer)
		return
	end
	watch()
	local lookup = { callbacks = { answer } } ---@type Beast.Git.RemoteLookup
	fetch(root, lookup)
	waiting[root] = lookup
end

return M
