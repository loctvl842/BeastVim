local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Root selection of docs/dev-specs/lsp-native-roots.md: which folder `root_markers` resolve to
-- in a monorepo (a repository with a nested package), by marker order.
--
--   monorepo/          .git  pyproject.toml
--   ├── pkg/           pyproject.toml
--   │   └── src/a.py
--   └── other/b.py
t.describe("lsp roots", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.Icon = require("beast.icon")
			_G.Key = Util.mod("beast.libs.key")
			_G.Toast = function() end
			require("beast.libs.lsp").setup({})

			local base = vim.fn.resolve(vim.fn.tempname())
			_G.mono = base .. "/monorepo"
			vim.fn.mkdir(_G.mono .. "/.git", "p")
			vim.fn.mkdir(_G.mono .. "/pkg/src", "p")
			vim.fn.mkdir(_G.mono .. "/other", "p")
			for _, f in ipairs({ "pyproject.toml", "pkg/pyproject.toml", "pkg/src/a.py", "other/b.py" }) do
				vim.fn.writefile({}, _G.mono .. "/" .. f)
			end

			_G.serial = 0
			---Register a fake server with `markers` and return the root its `root_dir` picks for `rel`
			---(a path relative to the monorepo) as a path relative to the monorepo, `"."` for the
			---monorepo itself, `false` when `on_dir` got no root, `"never"` when it was not called.
			---@param markers (string|string[])[]
			---@param rel? string a file under the monorepo, nil for an unnamed buffer
			---@return string|false
			_G.root_of = function(markers, rel)
				_G.serial = _G.serial + 1
				local name = "fake_root_" .. _G.serial
				require("beast.libs.lsp").register(name, { cmd = { "/bin/true" }, filetypes = { "x_root" }, root_markers = markers })
				local buf
				if rel then
					vim.cmd.edit(vim.fn.fnameescape(_G.mono .. "/" .. rel))
					buf = vim.api.nvim_get_current_buf()
				else
					buf = vim.api.nvim_create_buf(true, false)
				end
				local got = "never"
				vim.lsp.config[name].root_dir(buf, function(dir)
					got = dir or false
				end)
				if type(got) == "string" and got ~= "never" then
					got = got == _G.mono and "." or got:sub(#_G.mono + 2)
				end
				return got
			end
		end)
	end)

	---@param markers (string|string[])[]
	---@param rel? string
	---@return string|false
	local function root_of(markers, rel)
		return n.exec_lua(function(m, r)
			return _G.root_of(m, r)
		end, markers, rel)
	end

	t.describe("roots that do not change", function()
		t.it("a single repository marker gives the repository for both files", function()
			t.eq({ ".", "." }, { root_of({ ".git" }, "pkg/src/a.py"), root_of({ ".git" }, "other/b.py") })
		end)

		t.it("the outer marker listed first keeps the repository for the nested package", function()
			t.eq(".", root_of({ ".git", "pyproject.toml" }, "pkg/src/a.py"))
		end)

		t.it("a file outside the nested package gets the repository whatever the order", function()
			t.eq({ ".", "." }, { root_of({ "pyproject.toml", ".git" }, "other/b.py"), root_of({ { "pyproject.toml", ".git" } }, "other/b.py") })
		end)

		t.it("no marker found gives no root but still calls on_dir", function()
			t.eq(false, root_of({ "does-not-exist.marker" }, "pkg/src/a.py"))
		end)

		t.it("an unnamed buffer gives no root", function()
			t.eq(false, root_of({ ".git" }, nil))
		end)
	end)

	t.describe("roots that change with native lookup", function()
		t.it("the nested marker listed first gives the nested package", function()
			t.eq("pkg", root_of({ "pyproject.toml", ".git" }, "pkg/src/a.py"))
		end)

		t.it("markers in one nested list are equal, the nearest folder wins", function()
			t.eq("pkg", root_of({ { "pyproject.toml", ".git" } }, "pkg/src/a.py"))
		end)
	end)
end)
