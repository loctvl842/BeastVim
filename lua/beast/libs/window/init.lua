---Public surface for the window lib.
local config = require("beast.libs.window.config")
local layout = require("beast.libs.window.layout")
local win = require("beast.libs.window.win")
local api = vim.api

local M = {}

---@type Beast.Lib.Meta
M.meta = { name = "window", description = "Window layout, maximize, and resize animation" }

---A zoomed tab: the zoomed window, the editor size at that moment, and what zooming changed.
---@class Beast.Window.Zoom
---@field winid integer
---@field columns integer
---@field lines integer
---@field sizes Beast.Window.WinResizeData[] Previous sizes, only of the axes the zoom changed.

---@type table<integer, Beast.Window.Zoom> keyed by tabpage handle
local zooms = {}

local function apply(data)
	if vim.tbl_isempty(data) then
		return
	end
	if config.animation.enable then
		require("beast.libs.window.animate").run(data)
	else
		layout.apply(data)
	end
end

local function snapshot(winid, data)
	local sizes = {}
	for i, d in ipairs(data) do
		sizes[i] = {
			winid = d.winid,
			width = d.width and api.nvim_win_get_width(d.winid),
			height = d.height and api.nvim_win_get_height(d.winid),
		}
	end
	return { winid = winid, columns = vim.o.columns, lines = vim.o.lines, sizes = sizes }
end

---The sizes that end `zoom`: the previous ones while the editor still has the size they were
---measured in, equal splits otherwise.
---@param zoom Beast.Window.Zoom
---@return Beast.Window.WinResizeData[]
local function restore(zoom)
	if zoom.columns ~= vim.o.columns or zoom.lines ~= vim.o.lines then
		return layout.equalize_wins()
	end
	return vim.tbl_filter(function(d)
		return win.is_valid(d.winid)
	end, zoom.sizes)
end

---Fit the current tab's zoom to a resized editor.
local function refit()
	local zoom = zooms[api.nvim_get_current_tabpage()]
	if not zoom or not win.is_valid(zoom.winid) then
		return
	end
	require("beast.libs.window.animate").cancel()
	layout.apply(layout.merge(layout.maximize_win(zoom.winid)))
end

---Autocmds that end a zoom or keep it fitted. They do nothing in a tab that is not zoomed.
local function watch_zooms()
	local group = api.nvim_create_augroup("beast.window.maximize", { clear = true })

	api.nvim_create_autocmd("WinEnter", {
		group = group,
		callback = function()
			local tab = api.nvim_get_current_tabpage()
			local zoom = zooms[tab]
			local current = api.nvim_get_current_win()
			if not zoom or current == zoom.winid or win.is_floating(current) then
				return
			end
			zooms[tab] = nil
			apply(restore(zoom))
		end,
	})

	api.nvim_create_autocmd("VimResized", { group = group, callback = refit })

	api.nvim_create_autocmd("WinClosed", {
		group = group,
		callback = function(ctx)
			local id = tonumber(ctx.match)
			if id and not win.is_floating(id) then
				zooms[api.nvim_get_current_tabpage()] = nil
			end
		end,
	})
end

---Whether the current tab is zoomed.
function M.is_zoomed()
	return zooms[api.nvim_get_current_tabpage()] ~= nil
end

local function should_skip()
	return vim.g.beast_window_disabled or win.is_floating(api.nvim_get_current_win())
end

---Toggle full-screen maximize for the current window.
function M.maximize()
	if should_skip() then
		return
	end
	local tab = api.nvim_get_current_tabpage()
	local zoom = zooms[tab]
	if zoom then
		zooms[tab] = nil
		apply(restore(zoom))
		return
	end
	local current = api.nvim_get_current_win()
	local wd, hd = layout.maximize_win(current)
	local data = layout.merge(wd, hd)
	if vim.tbl_isempty(data) then
		return
	end
	zooms[tab] = snapshot(current, data)
	watch_zooms()
	apply(data)
end

---Equalize all windows (CTRL-W =).
function M.equalize()
	if should_skip() then
		return
	end
	zooms[api.nvim_get_current_tabpage()] = nil
	apply(layout.equalize_wins())
end

function M.enable()
	require("beast.libs.window.autocmds").register()
	config.autowidth.enable = true
end

function M.disable()
	require("beast.libs.window.autocmds").unregister()
	config.autowidth.enable = false
end

function M.toggle()
	if config.autowidth.enable then
		M.disable()
	else
		M.enable()
	end
end

---@param opts? Beast.Window.Config
function M.setup(opts)
	config.setup(opts)
	require("beast.command").register("window", {
		maximize = { run = M.maximize, desc = "Toggle maximize current window" },
		equalize = { run = M.equalize, desc = "Equalize window sizes" },
		["toggle-autowidth"] = { run = M.toggle, desc = "Toggle autowidth" },
	})
	if config.autowidth.enable then
		require("beast.libs.window.autocmds").register()
	end
end

return M
