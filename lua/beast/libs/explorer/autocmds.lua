local clipboard = require("beast.libs.explorer.clipboard")
local config = require("beast.libs.explorer.config")
local diagnostics = require("beast.libs.explorer.diagnostics")
local git = require("beast.libs.explorer.git")
local state = require("beast.libs.explorer.state")
local sticky = require("beast.libs.explorer.sticky")
local ui = require("beast.libs.explorer.ui")
local watch = require("beast.libs.explorer.watch")

local log = Log.get("explorer")

local M = {}

local HIDDEN_CURSOR = "a:block-BeastExplorerCursor"

---@type string?
local saved_guicursor = nil

local cursor_hidden = false

local function get_explorer_win()
	return state.view and state.view.win or nil
end

local function is_explorer_win(win)
	local explorer_win = get_explorer_win()
	return explorer_win and vim.api.nvim_win_is_valid(explorer_win) and win == explorer_win
end

local function hide_cursor()
	if cursor_hidden then
		return
	end
	if saved_guicursor == nil then
		saved_guicursor = vim.o.guicursor
	end
	vim.o.guicursor = HIDDEN_CURSOR
	cursor_hidden = true
end

local function restore_cursor()
	if not cursor_hidden then
		return
	end
	if saved_guicursor ~= nil then
		vim.o.guicursor = saved_guicursor
		saved_guicursor = nil
	end
	cursor_hidden = false
end

local function refresh_cursor()
	local current_win = vim.api.nvim_get_current_win()
	if is_explorer_win(current_win) then
		hide_cursor()
	else
		restore_cursor()
	end
end

-- Determine if window is floating
local function is_floating(win)
	local ok, cfg = pcall(vim.api.nvim_win_get_config, win)
	return ok and cfg and (cfg.relative or "") ~= ""
end

-- Collect modified, listed buffers
local function get_modified_buffers()
	local mods = {}
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buflisted and vim.bo[buf].modified then
			local name = vim.api.nvim_buf_get_name(buf)
			mods[name ~= "" and name or ("[No Name]#" .. tostring(buf))] = { buf = buf, modified = true }
		end
	end
	return mods
end
--- Mount cursor-hiding autocmds for the explorer window.
--- Safe to call multiple times.
function M.mount()
	if state.augroup then
		return
	end

	if not state.view or not state.view.buf or not state.view.win then
		return
	end

	state.augroup = vim.api.nvim_create_augroup("BeastExplorerUI_" .. tostring(vim.uv.hrtime()), { clear = true })

	vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter" }, {
		group = state.augroup,
		callback = function()
			refresh_cursor()
		end,
	})

	-- Track active file on every BufEnter (including clearing it when the
	-- current buffer is non-file/out-of-root), then sync explorer cursor.
	vim.api.nvim_create_autocmd("BufEnter", {
		group = state.augroup,
		callback = function()
			-- stylua: ignore
			if not (state.view and state.view:is_valid() and state.tree) then return end
			local path = vim.api.nvim_buf_get_name(0)
			local path_norm = nil ---@type string|nil
			local next_active = nil ---@type string|nil
			if path ~= "" and vim.fn.filereadable(path) == 1 then
				path_norm = vim.fn.fnamemodify(path, ":p"):gsub("/$", "")
				local root = state.tree.root.path
				if vim.fs.relpath(root, path_norm) then
					next_active = path_norm
				end
			end

			-- Out-of-root buffer: if it's a real file belonging to a different
			-- project, follow it by re-rooting the explorer (without stealing
			-- focus - only fires for actual files, never for terminal/quickfix/
			-- scratch buffers, which just clear the marker below).
			if not next_active then
				if path_norm then
					local new_root = Util.root()
					if new_root ~= state.tree.root.path then
						log.info("re-rooted", { path = new_root, buf = vim.api.nvim_get_current_buf(), why = "file outside root" })
						require("beast.libs.explorer").open(new_root)
						return
					end
				end
				ui.flush()
				return
			end

			-- Skip cursor sync if the explorer already focuses this exact path;
			-- still flush so the active-file marker updates immediately.
			local cur = state.current_node({ show_hidden = config.show_hidden })
			if cur and cur.path == next_active then
				ui.flush()
				return
			end

			-- Move focus; only re-render if the tree actually changed (e.g., expansion)
			local before = state.tree.version
			local ok = pcall(ui.focus_path, next_active)
			if not ok then
				return
			end
			if state.tree.version ~= before then
				ui.render()
			end
		end,
	})

	vim.api.nvim_create_autocmd("WinEnter", {
		group = state.augroup,
		callback = function()
			if not (state.view and state.view:is_valid() and state.tree) then
				return
			end
			local win = vim.api.nvim_get_current_win()
			-- Ignore transient floating windows (e.g. explorer inline prompt float).
			-- They are not real file context switches and should not trigger a flush.
			if is_floating(win) then
				return
			end
			if win == state.view.win then
				return
			end
			if View.win.is_normal(win) then
				state.source_win = win
			end
		end,
	})

	vim.api.nvim_create_autocmd("WinLeave", {
		group = state.augroup,
		callback = function()
			vim.schedule(function()
				if vim.api.nvim_get_current_win() then
					refresh_cursor()
				end
			end)
		end,
	})

	vim.api.nvim_create_autocmd("CmdlineEnter", {
		group = state.augroup,
		callback = function()
			restore_cursor()
		end,
	})

	vim.api.nvim_create_autocmd("CmdlineLeave", {
		group = state.augroup,
		callback = function()
			refresh_cursor()
		end,
	})

	vim.api.nvim_create_autocmd("WinClosed", {
		group = state.augroup,
		pattern = tostring(state.view.win),
		once = true,
		callback = function()
			restore_cursor()
			sticky.close()
			watch.stop_all()
			state.augroup = nil
		end,
	})

	-- Sticky ancestor headers: refresh on scroll / resize / cursor move.
	vim.api.nvim_create_autocmd("WinScrolled", {
		group = state.augroup,
		pattern = tostring(state.view.win),
		callback = function()
			sticky.refresh()
		end,
	})

	vim.api.nvim_create_autocmd("CursorMoved", {
		group = state.augroup,
		buf = state.view.buf,
		callback = function()
			sticky.refresh()
		end,
	})

	vim.api.nvim_create_autocmd({ "WinResized", "VimResized" }, {
		group = state.augroup,
		callback = function()
			sticky.refresh()
		end,
	})

	-- The explorer must stay a single window: :split, :vsplit and <C-w>v/s from it would show the
	-- same buffer twice. Close a window that still shows the explorer buffer after the command ran.
	-- Deferred, because the explorer's own open and split-open actions split from the explorer and
	-- swap in the file in the same tick.
	vim.api.nvim_create_autocmd("WinNew", {
		group = state.augroup,
		callback = function()
			vim.schedule(function()
				-- stylua: ignore
				if not (state.view and state.view:is_valid()) then return end

				local explorer_win = state.view.win
				for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
					if w ~= explorer_win and vim.api.nvim_win_is_valid(w) and vim.api.nvim_win_get_buf(w) == state.view.buf and not is_floating(w) then
						pcall(vim.api.nvim_win_close, w, true)
						pcall(vim.api.nvim_set_current_win, explorer_win)
						require("beast.libs.explorer.ui").restore_width()
					end
				end
			end)
		end,
	})

	-- Close Neovim when explorer is the last remaining non-floating window.
	-- If any buffer is modified, reveal it instead of quitting.
	vim.api.nvim_create_autocmd("WinClosed", {
		group = state.augroup,
		callback = function(args)
			vim.schedule(function()
				-- stylua: ignore
				if not (state.view and state.view:is_valid()) then return end

				local closing_win = tonumber(args.match)
				local wins = vim.api.nvim_tabpage_list_wins(0)
				local others = {}
				for _, w in ipairs(wins) do
					if w ~= closing_win and not is_floating(w) then
						others[#others + 1] = w
					end
				end

				if #others ~= 1 then
					return
				end

				local remaining = others[1]
				if not vim.api.nvim_win_is_valid(remaining) then
					return
				end
				local buf = vim.api.nvim_win_get_buf(remaining)
				if vim.bo[buf].filetype ~= "beast-explorer" then
					return
				end

				-- If any modified buffers exist, open one instead of quitting
				local mod = get_modified_buffers()
				for filename, info in pairs(mod) do
					if info.modified then
						local buf_name = filename
						local message = "Cannot close because one of the files is modified. Please save or discard changes."
						if vim.startswith(filename, "[No Name]#") then
							buf_name = string.sub(filename, 11)
							message = "Cannot close because an unnamed buffer is modified. Please save or discard this file."
						end
						Toast(message, vim.log.levels.WARN, { title = "Explorer" })
						local split_cmd = (config.side == "left") and "rightbelow vertical split" or "topleft vertical split"
						pcall(function(...)
							vim.cmd(...)
						end, split_cmd)
						pcall(require("beast.libs.explorer.ui").restore_width)
						pcall(function(...)
							vim.cmd(...)
						end, "b " .. buf_name)
						return
					end
				end

				-- Allow VimLeavePre to run by scheduling the quit
				vim.cmd("q!")
			end)
		end,
	})

	-- Refresh the tree when a buffer is written — covers same-process writes
	-- that may not fire fs_event reliably on all platforms.
	vim.api.nvim_create_autocmd("BufWritePost", {
		group = state.augroup,
		callback = function(ev)
			-- stylua: ignore
			if not (state.tree and state.view and state.view:is_valid()) then return end
			local file = ev.file ~= "" and ev.file or vim.api.nvim_buf_get_name(ev.buf)
			-- stylua: ignore
			if file == "" then return end
			local dir = vim.fn.fnamemodify(file, ":p:h")
			local root = state.tree.root.path
			if dir ~= root and dir:sub(1, #root + 1) ~= root .. "/" then
				return
			end
			local node = state.tree.nodes[dir]
			-- stylua: ignore
			if not node or not node.expanded then return end
			watch._schedule_refresh(dir)
			git.schedule_refresh({
				file = file,
				on_done = function()
					ui.flush()
					sticky.refresh()
				end,
			})
		end,
	})

	-- Full refresh on FocusGained — covers changes made while Neovim was backgrounded.
	vim.api.nvim_create_autocmd("FocusGained", {
		group = state.augroup,
		callback = function()
			-- stylua: ignore
			if not (state.tree and state.view and state.view:is_valid()) then return end
			-- Pick up a copy/cut/clear made by another Neovim session while this
			-- one was unfocused — the register is the source of truth, this is
			-- just refreshing the local (copy)/(cut) render cache from it.
			state.clipboard = clipboard.read()
			watch._schedule_refresh(state.tree.root.path)
			git.schedule_refresh(function()
				ui.flush()
				sticky.refresh()
			end)
		end,
	})

	-- React to in-process index mutations from beast.libs.git (stage/unstage/
	-- range-stage). `git apply --cached` only touches .git/index, which our
	-- fs_event watchers don't observe and which never produces a BufWritePost,
	-- so without this hook the explorer's git badges would stay stale until
	-- the next save or FocusGained.
	--
	-- NOTE: Event emitted from `lua/beast/libs/git/actions.lua` →
	-- `refresh_base_after_apply`. Payload: `{ buf, file }`.
	vim.api.nvim_create_autocmd("User", {
		group = state.augroup,
		pattern = "BeastGitIndexChanged",
		callback = function(ev)
			-- stylua: ignore
			if not (state.tree and state.view and state.view:is_valid()) then return end
			local file = ev.data and ev.data.file
			git.schedule_refresh({
				file = (file and file ~= "") and file or nil,
				on_done = function()
					ui.flush()
					sticky.refresh()
				end,
			})
		end,
	})

	-- Open buffers are exempt from hidden/gitignored filtering (see Tree:flat),
	-- so redraw when the buffer list changes. Scheduled: BufDelete fires while
	-- the buffer is still listed.
	vim.api.nvim_create_autocmd({ "BufAdd", "BufDelete" }, {
		group = state.augroup,
		callback = function()
			vim.schedule(function()
				-- stylua: ignore
				if not (state.tree and state.view and state.view:is_valid()) then return end
				ui.flush()
				sticky.refresh()
			end)
		end,
	})

	-- Re-filter and redraw when the shared visibility state (hidden/gitignored)
	-- changes, whether toggled from Explorer's own `H` key, Finder, the tabline
	-- buttons, or the global keymaps. No git re-fetch needed — only the flat()
	-- filter predicate changes, so a cache-busting touch + render is enough.
	vim.api.nvim_create_autocmd("User", {
		group = state.augroup,
		pattern = "BeastVisibilityChanged",
		callback = function()
			-- stylua: ignore
			if not (state.tree and state.view and state.view:is_valid()) then return end
			state.tree:_touch()
			ui.render()
			sticky.refresh()
		end,
	})

	-- Diagnostic badges: refresh on every DiagnosticChanged (debounced so the
	-- usual burst on attach / save coalesces into one rescan).
	vim.api.nvim_create_autocmd("DiagnosticChanged", {
		group = state.augroup,
		callback = function()
			-- stylua: ignore
			if not (state.tree and state.view and state.view:is_valid()) then return end
			diagnostics.schedule_refresh(function()
				ui.flush()
				sticky.refresh()
			end)
		end,
	})

	refresh_cursor()
end

return M
