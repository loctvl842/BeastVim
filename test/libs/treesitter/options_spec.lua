local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- 'indentexpr' and 'foldexpr' are set to Lua functions, not `v:lua` strings, and stay set when
-- `:e` re-fires FileType on the buffer.
t.describe("treesitter indent and fold options", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			-- The vendored lua `indents` query: the spec needs no installed query files.
			vim.opt.runtimepath:prepend(vim.fn.getcwd() .. "/test/libs/treesitter/fixtures")
			vim.cmd("filetype on") -- the child starts without filetype detection
			local ts = require("beast.libs.treesitter")
			ts.setup({ fold = { enable = true }, context = { enable = false } })
			ts.enable()
			-- A real `.lua` file, so the filetype comes from detection and FileType fires as in the editor.
			_G.open_lua = function()
				local path = vim.fn.tempname() .. ".lua"
				vim.fn.writefile({ "local function f()", "return 1", "end" }, path)
				vim.cmd.edit(path)
				return vim.api.nvim_get_current_buf()
			end
			_G.option_types = function()
				return { indent = type(vim.bo.indentexpr), fold = type(vim.wo.foldexpr) }
			end
		end)
	end)

	t.it("sets both options to functions when treesitter starts", function()
		t.eq(
			{ indent = "function", fold = "function" },
			n.exec_lua(function()
				_G.open_lua()
				return _G.option_types()
			end)
		)
	end)

	t.it("keeps them after :e re-fires FileType", function()
		t.eq(
			{ indent = "function", fold = "function" },
			n.exec_lua(function()
				_G.open_lua()
				vim.cmd.edit()
				return _G.option_types()
			end)
		)
	end)

	t.it("indents with == like the string form did", function()
		t.eq(
			"  return 1",
			n.exec_lua(function()
				local buf = _G.open_lua()
				vim.bo[buf].shiftwidth = 2
				vim.bo[buf].expandtab = true
				vim.api.nvim_win_set_cursor(0, { 2, 0 })
				vim.cmd("normal! ==")
				return vim.api.nvim_buf_get_lines(buf, 1, 2, false)[1]
			end)
		)
	end)
end)
