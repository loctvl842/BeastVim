-- Shared setup for the image specs: a fake host terminal (and tmux) in the child Nvim.
local h = require("test.helper")
local n = h.n

local M = { n = n }

---Start a child Nvim that believes it runs in `opts.term`, optionally inside tmux.
---Everything sent to the terminal is recorded instead of written.
---@param opts? { term?: string, tmux?: { top?: integer, left?: integer, position?: string, status?: string, limit?: string } }
function M.clear(opts)
	h.clear()
	n.exec_lua(function(o)
		for _, name in ipairs({ "TMUX", "TMUX_PANE", "ZELLIJ", "TERM_PROGRAM", "WEZTERM_PANE", "KITTY_WINDOW_ID", "GHOSTTY_RESOURCES_DIR" }) do
			vim.env[name] = nil
		end
		vim.env.TERM = "xterm-256color"
		vim.env.TERM_PROGRAM = o.term or "WezTerm"

		_G.sent = {}
		vim.api.nvim_ui_send = function(data)
			sent[#sent + 1] = data
		end

		if o.tmux then
			vim.env.TMUX = "/tmp/fake-tmux,1,0"
			vim.env.TMUX_PANE = "%7"
			_G.tmux = vim.tbl_extend("force", { top = 0, left = 0, position = "bottom", status = "on", limit = "" }, o.tmux)
			_G.tmux_cmds = {}
			local system = vim.system
			vim.system = function(cmd, ...)
				if cmd[1] ~= "tmux" then
					return system(cmd, ...)
				end
				tmux_cmds[#tmux_cmds + 1] = cmd
				local out = ("%d,%d,%s,%s,%s\n"):format(tmux.top, tmux.left, tmux.position, tmux.status, tmux.limit)
				return {
					wait = function()
						return { code = 0, stdout = out }
					end,
				}
			end
		end

		---Write a file that is a PNG as far as the size parser cares, and return its path.
		---@param width integer
		---@param height integer
		---@return string
		_G.png = function(width, height)
			local function be(v)
				return string.char(math.floor(v / 16777216) % 256, math.floor(v / 65536) % 256, math.floor(v / 256) % 256, v % 256)
			end
			local path = vim.fn.tempname() .. ".png"
			local f = assert(io.open(path, "wb"))
			f:write("\137PNG\r\n\26\n" .. be(13) .. "IHDR" .. be(width) .. be(height))
			f:close()
			return path
		end

		---What was sent, decoded: iTerm2 draws and the rows of erased rectangles.
		---@return { draws: table[], erases: table[] }
		_G.decode = function()
			local draws, erases = {}, {}
			for _, data in ipairs(sent) do
				local inner = data:match("^\27Ptmux;(.*)\27\\$")
				if inner then
					data = inner:gsub("\27\27", "\27")
				end
				for row, col, w, h_ in data:gmatch("\27%[(%d+);(%d+)H\27%]1337;File=size=%d+;width=(%d+);height=(%d+)") do
					draws[#draws + 1] = { row = tonumber(row), col = tonumber(col), width = tonumber(w), height = tonumber(h_) }
				end
				for row, col, w in data:gmatch("\27%[(%d+);(%d+)H\27%[(%d+)X") do
					erases[#erases + 1] = { row = tonumber(row), col = tonumber(col), width = tonumber(w) }
				end
			end
			return { draws = draws, erases = erases }
		end
	end, opts or {})
end

return M
