local M = {}

local hl = require("beast.hl_reload")
M.apply_highlights = hl.apply_highlights
M.reload_highlights = hl.reload_highlights

---@class Beast.Config
---@field key? Beast.Key.Config
---@field notify? Beast.Notify.Config
---@field toast? table
---@field messages? Beast.Messages.Config
---@field explorer? Beast.Explorer.Config
---@field packer? Beast.Packer.Config
---@field treesitter? Beast.Treesitter.Config
---@field finder? Beast.Finder.Config
---@field indent? Beast.Indent.Config
---@field markdown? Beast.Markdown.Config
---@field breadcrumb? Beast.Breadcrumb.Config
---@field bigfile? Beast.Bigfile.Config
---@field scroll? Beast.Scroll.Config
---@field session? Beast.Session.Config
---@field image? Beast.Image.Viewer.Opts
---@field starter? Beast.Starter.Config
---@field window? Beast.Window.Config
---@field autopairs? Beast.Autopairs.Config
---@field lsp? Beast.Lsp.Config
---@field visibility? Beast.Visibility.Config
---@field review? Beast.Review.Config
---@field git? Beast.Git.Config
---@field log? Beast.Log.Config
local defaults = {}

---@param opts? Beast.Config
function M.setup(opts)
	local user_starter_keys = opts and opts.starter and opts.starter.keys
	local cfg = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
	-- Opt-in: only render the BeastVim key rows when the user explicitly
	-- provided `starter.keys`. Otherwise fall through to the bare native intro.
	if user_starter_keys == nil then
		cfg.starter = cfg.starter or {}
		cfg.starter.keys = {}
	end

	-- Log is core, not a lib, and comes first: modules call `Log.get` at the top of their file, so
	-- everything loaded below (packer, option, every Util.mod lib) needs the global to exist. Nothing
	-- guards this: a module loaded before it fails on `Log` being nil.
	_G.Log = require("beast.log") ---@type Beast.Log
	-- `:Beast` exists before Log: Log registers its actions from its own setup.
	require("beast.command").setup()
	Log.setup(cfg.log or {})

	local packer = require("beast.libs.packer")

	require("beast.option")
	require("beast.visibility").setup(cfg.visibility)

	_G.Util = require("beast.util") ---@type Beast.Util
	Util.root.setup()
	_G.Theme = Util.mod("beast.theme") ---@type Beast.Theme
	_G.Key = Util.mod("beast.libs.key") ---@type Beast.Key
	_G.Git = Util.mod("beast.libs.git") ---@type Beast.Git
	_G.View = Util.mod("beast.libs.view") ---@type Beast.View
	_G.Icon = Util.mod("beast.icon") ---@type Beast.Icon
	-- Exposed early (not gated on the lazy FileType trigger below) so
	-- BeastVim/<Lang> extensions can call Treesitter.ensure_parser(lang) from
	-- their own plugin config regardless of load order. Util.mod only loads
	-- the module file itself here — ts.setup()/ts.enable() still run lazily.
	_G.Treesitter = Util.mod("beast.libs.treesitter") ---@type Beast.Treesitter
	-- Same rationale as Treesitter above: BeastVim/<Lang> extensions call
	-- Mason.ensure_package(...) from their own setup() regardless of load order.
	_G.Mason = Util.mod("beast.libs.mason") ---@type Beast.Mason

	packer.lazy("beast.theme", {
		event = { name = "VimEnter", defer = true },
		init = function()
			_G.Theme = Util.mod("beast.theme")
		end,
		setup = function()
			Theme.setup()
			hl.setup()
			-- Initial theme extraction (colorscheme should be loaded by packer)
			Theme.refresh()
			M.reload_highlights()
		end,
	})

	-- Notification
	require("beast.libs.notify").setup(cfg.notify or {})
	local toast = require("beast.libs.toast")
	_G.Toast = toast
	toast.setup(cfg.toast or {})

	-- Big file detection. Eager: `nvim file` fires FileType during startup, before any deferred
	-- trigger, and the guards in other libs ask it from their first FileType/attach.
	_G.Bigfile = Util.mod("beast.libs.bigfile") ---@type Beast.Bigfile
	Bigfile.setup(cfg.bigfile or {})

	-- Message UI (ui2 + toast routing). Eager: messages must never prompt, even at startup.
	require("beast.libs.messages").setup(cfg.messages or {})

	packer.lazy("beast.libs.confirm", {
		module = "beast.libs.confirm",
		setup = function(confirm)
			confirm.setup()
		end,
	})

	-- Inline image viewer (active only on terminals with a graphics protocol)
	require("beast.libs.image.viewer").setup(cfg.image or {})

	-- vim.ui.input replacement — must run eagerly (not via packer.lazy's
	-- module trigger): nothing in this config `require`s it directly, since
	-- Neovim/LSP internals call the global vim.ui.input(...) themselves, so
	-- the patch has to exist before anything might invoke it.
	require("beast.libs.input").setup()

	-- vim.ui.select replacement — must run eagerly, same rationale as
	-- vim.ui.input above.
	require("beast.libs.select").setup()

	require("beast.libs.confirm").setup()

	-- Statusline (declarative components, native %! evaluation)
	packer.lazy("beast.libs.statusline", {
		event = { name = "VimEnter", defer = true },
		setup = function(stl)
			local cpn = require("beast.libs.statusline.components")
			stl.setup({
				left = { cpn.git_branch, cpn.diagnostics, cpn.finder_lsp },
				right = {
					cpn.macro,
					cpn.claude,
					cpn.blink({ "supermaven" }),
					cpn.search_count,
					cpn.git_commit,
					cpn.position,
					cpn.filetype,
					cpn.shiftwidth,
					cpn.encoding,
					cpn.mode,
				},
			})
		end,
	})

	-- Search match counter (statusline component reads it directly; setup only
	-- wires the redraw hooks, so it can wait until after the first screen)
	packer.lazy("beast.libs.searchcount", {
		event = { name = "VimEnter", defer = true },
		setup = function(searchcount)
			searchcount.setup()
		end,
	})

	-- Breadcrumb / winbar (lazy — deferred past first screen update)
	packer.lazy("beast.libs.breadcrumb", {
		event = {
			{
				name = "BufWinEnter",
				defer = true,
				cond = function()
					return vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= ""
				end,
			},
			{
				name = "BufWritePost",
				defer = true,
				cond = function()
					return vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= ""
				end,
			},
			{ name = "FileType", pattern = "beastlog", defer = true },
		},
		setup = function(breadcrumb)
			breadcrumb.setup(cfg.breadcrumb or {})
		end,
	})

	-- Review (inline diff review of changes proposed by Claude Code). Always
	-- reachable through :Beast review (which loads the lib on demand); the IDE server
	-- only starts when opted in via `review = { enabled = true }`.
	-- Global keys (not buffer-local) so they are registered in the key lib and
	-- listed in the cheatsheet; each one reports when no review is pending.
	local review_spec = {
		-- stylua: ignore
		keys = {
			{ "<leader>ra", function() require("beast.libs.review").accept() end, mode = "n", desc = "Accept review hunk", group = "Review" },
			{ "<leader>rr", function() require("beast.libs.review").reject() end, mode = "n", desc = "Reject review hunk", group = "Review" },
			{ "<leader>rA", function() require("beast.libs.review").accept_all() end, mode = "n", desc = "Accept all review hunks", group = "Review" },
			{ "<leader>rR", function() require("beast.libs.review").reject_all() end, mode = "n", desc = "Reject all review hunks", group = "Review" },
			{ "]r", function() require("beast.libs.review").next_hunk() end, mode = "n", desc = "Next review hunk", group = "Review" },
			{ "[r", function() require("beast.libs.review").prev_hunk() end, mode = "n", desc = "Previous review hunk", group = "Review" },
		},
		setup = function(review)
			review.setup(cfg.review or {})
		end,
	}
	if cfg.review and cfg.review.enabled then
		review_spec.event = { name = "VimEnter", defer = true }
	end
	packer.lazy("beast.libs.review", review_spec)

	-- Session (auto-save/restore per project dir + git branch)
	packer.lazy("beast.libs.session", {
		-- `:restart` re-sources its session right after VimEnter, so setup must already be
		-- listening by then. Normal starts keep the deferred trigger.
		event = { name = "VimEnter", defer = vim.v.startreason ~= "restart" },
		setup = function(session)
			session.setup(cfg.session or {})
			if session.exists() then
				Key.set({
					"<leader>s",
					function()
						session.load()
					end,
					once = true,
					mode = "n",
					desc = "Loading last session",
					group = "Session",
				})
			end
		end,
	})

	-- Tabline (lazy — deferred past first screen update)
	packer.lazy("beast.libs.tabline", {
		event = {
			{
				name = "BufWinEnter",
				defer = true,
			},
			{
				name = "BufWritePost",
				defer = true,
			},
			{ name = "FileType", pattern = "beastlog", defer = true },
		},
	  -- stylua: ignore
		keys = {
			{ "[B", function() require("beast.libs.tabline").move_prev() end, mode = "n", desc = "Move buffer prev", group = "Tabline" },
      { "]B", function() require("beast.libs.tabline").move_next() end, mode = "n", desc = "Move buffer next", group = "Tabline" },
		},
		init = function()
			vim.opt.showtabline = 0 -- (0: never, 1: always, 2: when there are multiple tabs) - defer to 'tabline'
		end,
		setup = function(tabline)
			tabline.setup({
				max_name_width = 30,
				min_cell_width = 18,
				sidebar_filetypes = { ["beast-explorer"] = "EXPLORER" },
				show_close_button = true,
				show_modified = true,
				show_diagnostics = true,
				show_pid = true,
			})
		end,
	})

	-- Statuscolumn (lazy — deferred past first screen update)
	packer.lazy("beast.libs.statuscolumn", {
		event = {
			{
				name = "BufWinEnter",
				defer = true,
				cond = function()
					return vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= ""
				end,
			},
			{
				name = "BufWritePost",
				defer = true,
				cond = function()
					return vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= ""
				end,
			},
			{ name = "FileType", pattern = "beastlog", defer = true },
		},
		setup = function(stc)
			stc.setup({})
		end,
	})

	-- Git (lazy — attaches per buffer on BufReadPost)
	packer.lazy("beast.libs.git", {
		event = { name = "BufReadPost", defer = true },
	    -- stylua: ignore
	    keys = {
	      { "]c", function() require("beast.libs.git").next_hunk({ target = "all" }) end, mode = "n", desc = "Next hunk", group = "Git" },
	      { "[c", function() require("beast.libs.git").prev_hunk({ target = "all" }) end, mode = "n", desc = "Previous hunk", group = "Git" },
	      { "<leader>gp", function() require("beast.libs.git").preview_hunk() end, mode = { "n", "x" }, desc = "Preview hunk(s)", group = "Git" },
	      { "<leader>gs", function() require("beast.libs.git").stage_hunk() end, mode = { "n", "x" }, desc = "Stage hunk (toggle)", group = "Git" },
	      { "<leader>gu", function() require("beast.libs.git").unstage_hunk() end, mode = { "n", "x" }, desc = "Unstage hunk (explicit)", group = "Git" },
	      { "<leader>gr", function() require("beast.libs.git").reset_hunk() end, mode = { "n", "x" }, desc = "Reset hunk", group = "Git" },
	      { "<leader>g.", function() require("beast.libs.git").repeat_action() end, mode = "n", desc = "Repeat last git action", group = "Git" },
	      { "<leader>gl", function() require("beast.libs.git").blame_line() end, mode = "n", desc = "Blame current line", group = "Git" },
	      { "<leader>gL", function() require("beast.libs.git").blame() end, mode = "n", desc = "Blame file (side window)", group = "Git" },
	      { "<leader>gtb", function() require("beast.libs.git").toggle_current_line_blame() end, mode = "n", desc = "Toggle current-line blame", group = "Git" },
	    },
		setup = function(g)
			g.setup(cfg.git or {})
		end,
	})

	local function startup_dir()
		if vim.fn.argc() ~= 1 then
			return
		end

		---@type string
		---@diagnostic disable-next-line: assign-type-mismatch
		local path = vim.fn.argv(0)
		if vim.fn.isdirectory(path) == 1 then
			return vim.fn.fnamemodify(path, ":p"):gsub("/$", "")
		end
	end
	-- Explorer (lazy — deferred to first <leader>e press or VimEnter with no file)
	packer.lazy("beast.libs.explorer", {
		-- Session restore calls require("beast.libs.explorer").open() directly
		-- (bypassing the keys/event triggers below), so this module trigger
		-- ensures setup() still runs first even when that's the first touch.
		module = "beast.libs.explorer",
		keys = {
			{
				"<leader>e",
				function()
					require("beast.libs.explorer").toggle()
				end,
				desc = "Toggle explorer panel",
				group = "Explorer",
			},
		},
		event = {
			name = "VimEnter",
			defer = true,
			cond = function()
				return startup_dir() ~= nil
			end,
		},
		setup = function(explorer)
			explorer.setup(cfg.explorer or {})

			local dir = startup_dir()
			if dir then
				explorer.open(dir)
			end
		end,
	})

	-- Indent scope indicator (lazy — activate on first buffer with content)
	packer.lazy("beast.libs.indent", {
		event = {
			{
				name = "BufReadPost",
				defer = true,
				cond = function()
					return vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= ""
				end,
			},
			{
				name = "BufWritePost",
				defer = true,
				cond = function()
					return vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= ""
				end,
			},
		},
		setup = function(indent)
			indent.setup(cfg.indent or {})
		end,
	})

	-- Treesitter (lazy — enable builtin highlighting + fold on FileType)
	packer.lazy("beast.libs.treesitter", {
		event = {
			name = "FileType",
			defer = true,
			cond = function()
				return vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= ""
			end,
		},
		setup = function(ts)
			ts.setup(cfg.treesitter or {})
			ts.enable()
		end,
	})

	-- Git.setup runs lazily, but the host overrides must apply to the check below, which runs as the keys register.
	if cfg.git then
		require("beast.libs.git.config").setup(cfg.git)
	end
	-- The GitHub and GitLab pickers have keys only where the project has a remote of that host (decided at
	-- startup; a host that merely looks like it still gets the picker's own check). The `done` form of
	-- `cond` keeps startup from waiting on git.
	local function on_github(done)
		Git.has_provider_async("github", Util.root(), done)
	end
	local function on_gitlab(done)
		Git.has_provider_async("gitlab", Util.root(), done)
	end

	packer.lazy("beast.libs.finder", {
		setup = function(finder)
			finder.setup(cfg.finder or {})
		end,
	   -- stylua: ignore
		keys = {
			{ "<leader>f", function() require("beast.libs.finder").open("files") end, desc = "Find files" },
			{ "<leader>b", function() require("beast.libs.finder").open("buffers") end, desc = "Find buffers" },
			{ "<leader>F", function() require("beast.libs.finder").open("live_grep") end, desc = "Live grep" },
			{ "<leader>h", function() require("beast.libs.finder").open("help_tags") end, desc = "Help tags" },
			{ "<leader>gc", function() require("beast.libs.finder").open("git_commits") end, desc = "Git commits" },
			{ "<leader>gb", function() require("beast.libs.finder").open("git_branches") end, desc = "Git branches" },
			{ "<leader>ghp", function() require("beast.libs.finder").open("gh_pr") end, desc = "GitHub pull requests", group = "GitHub", cond = on_github },
			{ "<leader>ghi", function() require("beast.libs.finder").open("gh_issue") end, desc = "GitHub issues", group = "GitHub", cond = on_github },
			{ "<leader>gmr", function() require("beast.libs.finder").open("gl_mr") end, desc = "GitLab merge requests", group = "GitLab", cond = on_gitlab },
			{ "<leader>gmi", function() require("beast.libs.finder").open("gl_issue") end, desc = "GitLab issues", group = "GitLab", cond = on_gitlab },
			{
				"<leader>c",
				function()
					local original = vim.g.colors_name or "default"
					require("beast.libs.finder").open("colorschemes", {
						preview = false,
						layout = "cards",
						separators = true,
						backdrop = false,
						freeze_colors = true,
						initial_text = original,
						on_preview = function(item)
							-- Skip the theme that is already active (the picker previews its first row on open).
							if item.text ~= vim.g.colors_name then
								pcall(vim.cmd.colorscheme, item.text)
							end
						end,
						on_close = function(confirmed)
							if not confirmed and vim.g.colors_name ~= original then
								pcall(vim.cmd.colorscheme, original)
							end
						end,
					})
				end,
				desc = "Colorschemes",
			},
		},
	})

	-- Markdown drawing (lazy, sync: it must own conceal before treesitter highlights the buffer)
	packer.lazy("beast.libs.markdown", {
		filetype = "markdown",
		setup = function(markdown)
			markdown.setup(cfg.markdown or {})
		end,
	})

	-- Smooth viewport scrolling (lazy — activate after first buffer read)
	packer.lazy("beast.libs.scroll", {
		event = { name = "BufReadPost", defer = true },
		setup = function(scroll)
			scroll.setup(cfg.scroll or {})
		end,
	})

	-- Window auto-resize + maximize (lazy — needs a second window to be useful)
	packer.lazy("beast.libs.window", {
		event = { name = "WinNew", defer = true },
	   -- stylua: ignore
	 	keys = {
	 		{ "<leader>zz",  function() require("beast.libs.window").maximize() end, desc = "Zoom window", group = "Window" },
	 		{ "<leader>z=", function() require("beast.libs.window").equalize() end, desc = "Equalize windows", group = "Window" },
	 	},
		setup = function(window)
			window.setup(cfg.window or {})
		end,
	})

	-- Autopairs (lazy — install mappings on first InsertEnter)
	packer.lazy("beast.libs.autopairs", {
		event = {
			{
				name = "InsertEnter",
				defer = false,
				cond = function()
					return vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= ""
				end,
			},
			{ name = "CmdlineEnter", defer = false },
		},
    -- stylua: ignore
		keys = {
			{ "<leader>up", function() require("beast.libs.autopairs").toggle() end, desc = "Toggle autopairs", group = "Autopairs" },
		},
		setup = function(autopairs)
			autopairs.setup(cfg.autopairs or {
				skip_next = [=[[%w%%%'%[%"%.%`%$]]=],
				skip_ts = { "string" },
				skip_unbalanced = true,
				markdown = true,
			})
			autopairs.enable()
		end,
	})

	packer.lazy("beast.libs.key", {
		event = "VimEnter",
		init = function()
			_G.Key = Util.mod("beast.libs.key") ---@type Beast.Key
		end,
		setup = function()
			Key.setup(cfg.key or {})
			Key.safe_set("n", "<leader>d", View.buf.delete, { desc = "Close current buffer", group = "Buffer" })
			Key.safe_set("n", "<leader>n", function()
				require("beast.libs.notify").dismiss()
				require("beast.libs.toast").dismiss()
			end, { desc = "Dismiss all notifications", group = "Notify" })
	     -- stylua: ignore
	     Key.safe_set("n", "<leader>p", function() require("beast.libs.packer.ui").open() end, { desc = "Open packer UI", group = "Packer" })
	     -- stylua: ignore
	     Key.safe_set("n", "<leader>uh", function() require("beast.visibility").toggle_hidden() end, { desc = "Toggle hidden files", group = "Visibility" })
	     -- stylua: ignore
	     Key.safe_set("n", "<leader>ug", function() require("beast.visibility").toggle_gitignored() end, { desc = "Toggle gitignored files", group = "Visibility" })
		end,
	})

	_G.Lsp = Util.mod("beast.libs.lsp") ---@type Beast.Lsp
	-- LSP infrastructure (eager — must register the LspAttach dispatcher before
	-- any FileType autocmd fires, so server `register()` calls from anywhere
	-- downstream resolve correctly; the LSP client itself loads on first use).
	Lsp.setup(cfg.lsp or {})
	-- Buffer-local LSP navigation keymaps backed by the finder picker.
	-- Each is gated on the attached client supporting the corresponding method.
	Lsp.on_attach(function(client, bufnr)
		local bind = function(lhs, method, source, desc)
			if not client:supports_method(method) then
				return
			end
			Key.safe_set("n", lhs, function()
				require("beast.libs.finder").open(source)
			end, { buffer = bufnr, desc = desc, group = "LSP" })
		end
		bind("gd", "textDocument/definition", "lsp_definitions", "Goto definition")
		bind("gr", "textDocument/references", "lsp_references", "Goto references")
		bind("gD", "textDocument/declaration", "lsp_declarations", "Goto declaration")
		bind("gi", "textDocument/implementation", "lsp_implementations", "Goto implementation")
		Key.safe_set("n", "gl", function()
			vim.diagnostic.open_float(nil, { source = true })
		end, { group = "LSP", desc = "Show diagnostics" })
		Key.safe_set("n", "<leader>lr", vim.lsp.buf.rename, { group = "LSP", desc = "Rename" })
		Key.safe_set({ "n", "x" }, "<leader>la", vim.lsp.buf.code_action, { group = "LSP", desc = "Code action" })
	end)

	-- stylua: ignore
	_G.gh = function(x) return "https://github.com/" .. x end

	packer.setup(cfg.packer or {})

	cfg.starter.keys[#cfg.starter.keys + 1] = { verb = "press", key = "<leader>p", desc = "to manage plugins" }
	cfg.starter.keys[#cfg.starter.keys + 1] = { verb = "press", key = "<leader>f", desc = "to find files" }
	-- Starter screen (eager — must register VimEnter autocmd before VimEnter fires)
	require("beast.libs.starter").setup(cfg.starter)
end

return M
