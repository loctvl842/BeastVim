-- BeastVim LSP infrastructure library.
--
-- Thin wrapper over Neovim 0.13's `vim.lsp.config` + `vim.lsp.enable` +
-- `LspAttach`. The lib owns POLICY (diagnostics, capabilities, keymap
-- dispatch); it does NOT own per-server knowledge — server configs are
-- registered by callers (typically future `BeastVim/<Lang>` extensions)
-- via `M.register(name, cfg)`.
--
-- See docs/dev-specs/lsp-init.md for the design rationale.

local config = require("beast.libs.lsp.config")
local log = Log.get("lsp")

---@class Beast.Lsp
local M = {}

---@type Beast.Lib.Meta
M.meta = { name = "lsp", description = "LSP configuration and lifecycle infrastructure" }

M._initialized = false

-- BeastVim-specific fields that are NOT part of vim.lsp.Config and must be
-- stripped before passing to `vim.lsp.config()`. They are forwarded to the
-- attach dispatcher instead. `enabled` is a preflight predicate (see register).
local BEAST_FIELDS = { keys = true, on_attach = true, enabled = true }

---Split a registration spec into the native `vim.lsp.Config` fields and the
---BeastVim extension fields (`keys`, `on_attach`, `enabled`).
---@param cfg table
---@return table lsp_cfg
---@return table extras
local function split_spec(cfg)
	local lsp_cfg, extras = {}, {}
	for k, v in pairs(cfg) do
		if BEAST_FIELDS[k] then
			extras[k] = v
		else
			lsp_cfg[k] = v
		end
	end
	return lsp_cfg, extras
end

---Build a `root_dir` function from `root_markers`, replacing Neovim's
---priority-ordered lookup. Each ancestor directory is scored by how many of
---the markers it contains; the highest score wins and ties go to the nearest
---directory. So a repo root with `.git` + `pyproject.toml` beats a nested
---package that only has `pyproject.toml`.
---@param markers (string|string[])[]
---@return fun(bufnr: integer, on_dir: fun(root_dir?: string))
local function scored_root_dir(markers)
	---@diagnostic disable-next-line: undefined-field
	local flat = vim.iter(markers):flatten():totable()
	return function(bufnr, on_dir)
		local name = vim.api.nvim_buf_get_name(bufnr)
		if name == "" then
			return on_dir(nil)
		end
		local best, best_score = nil, 0
		for dir in vim.fs.parents(name) do
			local score = 0
			for _, marker in ipairs(flat) do
				if vim.uv.fs_stat(dir .. "/" .. marker) then
					score = score + 1
				end
			end
			if score > best_score then
				best, best_score = dir, score
			end
		end
		on_dir(best)
	end
end

---Wrap `root_dir` so a big buffer never starts a client: Neovim only starts
---one once `on_dir` is called. A static or absent `root_dir` is passed through
---`on_dir` unchanged, which starts the client the same way Neovim would.
---@param root_dir string|fun(bufnr: integer, on_dir: fun(root_dir?: string))|nil
---@return fun(bufnr: integer, on_dir: fun(root_dir?: string))
local function skip_big_buffers(root_dir)
	return function(bufnr, on_dir)
		-- stylua: ignore
		if require("beast.libs.bigfile").disabled(bufnr, "lsp") then return end
		if type(root_dir) == "function" then
			return root_dir(bufnr, on_dir)
		end
		on_dir(root_dir)
	end
end

---Build a multi-line summary of LSP state focused on the current buffer.
---@return string
local function build_info()
	local buf = vim.api.nvim_get_current_buf()
	local disp = require("beast.libs.lsp.attach")
	local caps = require("beast.libs.lsp.capabilities")
	local lines = {}

	local servers = vim.tbl_keys(disp.servers)
	table.sort(servers)
	table.insert(lines, string.format("Registered servers (%d): %s", #servers, table.concat(servers, ", ")))
	table.insert(lines, string.format("Global subscribers: %d", #disp.subscribers))
	table.insert(lines, string.format("Capability contributors: %d", #caps.contributors))
	table.insert(lines, "")

	local clients = vim.lsp.get_clients({ bufnr = buf })
	if #clients == 0 then
		table.insert(lines, string.format("No clients attached to buffer %d", buf))
	else
		table.insert(lines, string.format("Clients attached to buffer %d:", buf))
		for _, c in ipairs(clients) do
			local root = c.root_dir or "(none)"
			table.insert(lines, string.format("  • %s (id=%d) root=%s", c.name, c.id, root))
		end
	end

	return table.concat(lines, "\n")
end

---Show BeastVim LSP state for the current buffer.
function M.info()
	vim.notify(build_info(), vim.log.levels.INFO, { title = "BeastVim LSP" })
end

---@param opts? Beast.Lsp.Config
function M.setup(opts)
	if M._initialized then
		return
	end
	M._initialized = true

	config.setup(opts)
	vim.diagnostic.config(config.diagnostics)
	require("beast.libs.lsp.attach").setup()
	require("beast").apply_highlights("beast.libs.lsp.highlights")
	require("beast.command").register("lsp", {
		info = { run = M.info, desc = "Show BeastVim LSP state for current buffer" },
	})
end

---Register an LSP server. Merges the spec into `vim.lsp.config(name, ...)`
---and enables it via `vim.lsp.enable(name)`.
---
---Accepts the full `vim.lsp.Config` shape plus BeastVim extensions:
---  - `keys`      — buffer-local keymaps bound on LspAttach (see keys.lua)
---  - `on_attach` — per-server hook, runs before global subscribers
---  - `enabled`   — preflight `fun(): boolean`; if it returns false, the
---                  server is recorded but not enabled (cheap binary checks,
---                  project-marker gates, etc.)
---
---`root_markers` (when `root_dir` is not given) is resolved by score, not
---priority: the ancestor directory containing the most markers wins, ties
---go to the nearest (see `scored_root_dir`).
---
---Capabilities default to a snapshot of `M.capabilities()` taken at register
---time (Neovim's vim.lsp validator strictly requires a table). To pick up
---contributors registered later (e.g. blink.cmp on InsertEnter), we also
---install a `before_init` hook that re-resolves `M.capabilities()` and
---assigns it to the outgoing `initialize` request's params. Any caller-
---provided `before_init` is chained, not replaced.
---
---Re-registering the same name re-stamps the dispatcher extras and re-runs
---`vim.lsp.config` (which deep-merges into the existing entry — Neovim has no
---public "clear" path, so removed keys from the prior cfg persist; overwritten
---keys are replaced as expected).
---@param name string
---@param cfg table
function M.register(name, cfg)
	local lsp_cfg, extras = split_spec(cfg or {})

	local disp = require("beast.libs.lsp.attach")

	if extras.enabled and extras.enabled() == false then
		disp.register_server(name, extras)
		log.debug("server skipped", { name = name })
		return
	end

	if lsp_cfg.root_markers and lsp_cfg.root_dir == nil then
		lsp_cfg.root_dir = scored_root_dir(lsp_cfg.root_markers)
	end
	lsp_cfg.root_dir = skip_big_buffers(lsp_cfg.root_dir)

	if lsp_cfg.capabilities == nil then
		-- Snapshot so vim.lsp.start_client's validator accepts the cfg.
		lsp_cfg.capabilities = M.capabilities()
		-- Re-resolve at initialize-request time so late contributors win.
		local user_before_init = lsp_cfg.before_init
		lsp_cfg.before_init = function(params, conf)
			local resolved = M.capabilities()
			params.capabilities = resolved
			conf.capabilities = resolved
			if user_before_init then
				user_before_init(params, conf)
			end
		end
	end

	vim.lsp.config(name, lsp_cfg)
	vim.lsp.enable(name)

	disp.register_server(name, extras)
	log.info("server registered", { name = name })
end

---Tear down a previously registered server. Stops the auto-start FileType
---autocmd and removes the dispatcher extras. Does NOT stop already-attached
---clients — use `:lsp stop <name>` for that. The stored
---`vim.lsp.config[name]` entry is left intact (no public clear in Neovim),
---so re-enabling later with the same name will resume the prior cfg unless
---a fresh `register()` overwrites it.
---@param name string
function M.unregister(name)
	vim.lsp.enable(name, false)
	require("beast.libs.lsp.attach").servers[name] = nil
	log.info("server unregistered", { name = name })
end

---Merged client capabilities (base + all contributors).
---@return table
function M.capabilities()
	return require("beast.libs.lsp.capabilities").get()
end

---Register an additional capabilities contribution. Accepts a table or a
---function returning a table.
---@param contrib table|fun(): table
function M.add_capabilities(contrib)
	require("beast.libs.lsp.capabilities").add(contrib)
end

---Subscribe to LspAttach. The callback runs after per-server handlers.
---@param fn fun(client: vim.lsp.Client, bufnr: integer)
function M.on_attach(fn)
	require("beast.libs.lsp.attach").subscribe(fn)
end

return M
