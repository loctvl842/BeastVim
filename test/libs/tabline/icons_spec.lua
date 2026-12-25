local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- File icons of the tabline: looked up through nvim-web-devicons, reused while their inputs are unchanged.
t.describe("tabline icons", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			-- A devicons stand-in that counts its calls. It must exist before the context module loads.
			_G.calls = 0
			package.preload["nvim-web-devicons"] = function()
				return {
					get_icon_color = function(_, ext, opts)
						_G.calls = _G.calls + 1
						if ext ~= "" then
							return "E:" .. ext, "#112233"
						end
						return (opts or {}).default and "D" or nil, "#000000"
					end,
					get_icon_color_by_filetype = function(ft)
						_G.calls = _G.calls + 1
						return "F:" .. ft, "#445566"
					end,
				}
			end
			_G.context = require("beast.libs.tabline.context")
			_G.dir = (function()
				local d = vim.fn.tempname()
				vim.fn.mkdir(d, "p")
				return vim.uv.fs_realpath(d) or d
			end)()
			---Edit a one-line file `name` from the temp dir and return its buffer number.
			_G.open = function(name)
				local path = _G.dir .. "/" .. name
				vim.fn.writefile({ "x" }, path)
				vim.cmd.edit(path)
				return vim.api.nvim_get_current_buf()
			end
			---Icon table of the buffer after a fresh context build.
			_G.icon_of = function(buf)
				return _G.context.build({}).icons_by_buf[buf]
			end
		end)
	end)

	t.after_each(function()
		n.exec_lua("vim.fn.delete(_G.dir, 'rf')")
	end)

	t.it("looks an icon up once per buffer, then reuses it", function()
		t.eq(
			{ 2, 0 },
			n.exec_lua(function()
				_G.open("a.lua")
				_G.open("b.py")
				_G.context.build({})
				local first = _G.calls
				_G.calls = 0
				_G.context.build({})
				return { first, _G.calls }
			end)
		)
	end)

	t.it("stores the display width of the icon", function()
		t.eq(
			{ "E:lua", 5 },
			n.exec_lua(function()
				local info = _G.icon_of(_G.open("a.lua"))
				return { info.icon, info.width }
			end)
		)
	end)

	t.it("looks up again when the buffer is renamed", function()
		t.eq(
			{ "E:lua", "E:py" },
			n.exec_lua(function()
				local buf = _G.open("a.lua")
				local before = _G.icon_of(buf).icon
				vim.api.nvim_buf_set_name(buf, _G.dir .. "/a.py")
				return { before, _G.icon_of(buf).icon }
			end)
		)
	end)

	t.it("looks up again when the filetype changes", function()
		t.eq(
			{ "F:text", "F:markdown" },
			n.exec_lua(function()
				-- no extension: the icon comes from the filetype
				local buf = _G.open("README")
				vim.bo[buf].filetype = "text"
				local before = _G.icon_of(buf).icon
				vim.bo[buf].filetype = "markdown"
				return { before, _G.icon_of(buf).icon }
			end)
		)
	end)

	t.it("looks up again after a colorscheme reload", function()
		t.eq(
			{ 1, 1 },
			n.exec_lua(function()
				_G.open("a.lua")
				_G.context.build({})
				_G.calls = 0
				_G.context.build({})
				local reused = _G.calls
				require("beast.libs.tabline.icons").clear_cache() -- what highlights.post_apply does
				_G.context.build({})
				return { reused == 0 and 1 or 0, _G.calls }
			end)
		)
	end)

	t.it("looks up again when the background changes", function()
		t.eq(
			1,
			n.exec_lua(function()
				require("beast.libs.tabline").setup({})
				_G.open("a.lua")
				_G.context.build({})
				_G.calls = 0
				vim.o.background = vim.o.background == "dark" and "light" or "dark"
				_G.context.build({})
				return _G.calls
			end)
		)
	end)

	t.it("does not keep more entries than its cap", function()
		t.eq(
			3,
			n.exec_lua(function()
				_G.context.icon_cache_max = 2
				_G.open("a.lua")
				_G.open("b.lua")
				_G.open("c.lua")
				_G.context.build({})
				_G.calls = 0
				_G.context.build({}) -- over the cap: starts from an empty cache
				return _G.calls
			end)
		)
	end)
end)
