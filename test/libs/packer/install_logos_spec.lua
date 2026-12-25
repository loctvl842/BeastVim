local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- install.load_logos reads the configured drawings from the runtimepath; a bad file only means no logo.
t.describe("packer install logos", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.logo_warned = {}
			local logger = {
				warn = function(msg, ctx)
					table.insert(_G.logo_warned, { msg = msg, path = ctx.path, err = ctx.err })
				end,
			}
			_G.Log = {
				get = function()
					return logger
				end,
			}
			-- a runtimepath folder with drawings to play with
			local root = vim.fn.tempname()
			vim.fn.mkdir(root .. "/art", "p")
			vim.opt.runtimepath:prepend(root)
			_G.logo_root = root
			_G.logo_write = function(name, text)
				local f = assert(io.open(root .. "/art/" .. name, "w"))
				f:write(text)
				f:close()
			end
		end)
	end)

	local function load_with(logos)
		return n.exec_lua(function(list)
			require("beast.libs.packer.config").setup({ install = { logos = list } })
			local out = {}
			for _, l in ipairs(require("beast.libs.packer.install").load_logos()) do
				table.insert(out, { l.width, l.height })
			end
			return { out, _G.logo_warned }
		end, logos)
	end

	t.it("loads the five shipped drawings by default", function()
		t.eq(
			{ { 100, 56 }, { 50, 28 }, { 42, 24 }, { 25, 14 }, { 20, 11 } },
			n.exec_lua(function()
				local out = {}
				for _, l in ipairs(require("beast.libs.packer.install").load_logos()) do
					table.insert(out, { l.width, l.height })
				end
				return out
			end)
		)
	end)

	t.it("180 x 33 gets the small drawing, 180 x 37 the compact one, 135 x 28 and 135 x 23 the braille one, 135 x 20 the tiny one", function()
		t.eq(
			{ 24, 28, 14, 14, 11 },
			n.exec_lua(function()
				local logo = require("beast.libs.packer.logo")
				local logos = require("beast.libs.packer.install").load_logos()
				return {
					logo.pick(logos, 180, 33).height,
					logo.pick(logos, 180, 37).height,
					logo.pick(logos, 135, 28).height,
					logo.pick(logos, 135, 23).height,
					logo.pick(logos, 135, 20).height,
				}
			end)
		)
	end)

	t.it("a replaced list loads any small drawing", function()
		n.exec_lua(function()
			_G.logo_write("small.txt", "XX\nX\n")
		end)
		t.eq({ { { 2, 2 } }, {} }, load_with({ "art/small.txt" }))
	end)

	t.it("skips a missing file and logs it once", function()
		t.eq({ {}, { { msg = "logo unusable", path = "art/none.txt", err = "not found on the runtimepath" } } }, load_with({ "art/none.txt" }))
	end)

	t.it("skips an empty file", function()
		n.exec_lua(function()
			_G.logo_write("empty.txt", "")
		end)
		t.eq({ {}, { { msg = "logo unusable", path = "art/empty.txt", err = "no ink" } } }, load_with({ "art/empty.txt" }))
	end)

	t.it("skips a file that cannot be read", function()
		n.exec_lua(function()
			vim.fn.mkdir(_G.logo_root .. "/art/dir.txt")
		end)
		t.eq({ {}, { { msg = "logo unusable", path = "art/dir.txt", err = "cannot read the file" } } }, load_with({ "art/dir.txt" }))
	end)

	t.it("skips a drawing with a tab", function()
		n.exec_lua(function()
			_G.logo_write("tab.txt", "X\tX")
		end)
		t.eq({ {}, { { msg = "logo unusable", path = "art/tab.txt", err = "tab character" } } }, load_with({ "art/tab.txt" }))
	end)

	t.it("skips a drawing with a double-width character", function()
		n.exec_lua(function()
			_G.logo_write("wide.txt", "X\u{1F43A}")
		end)
		t.eq(
			{ {}, { { msg = "logo unusable", path = "art/wide.txt", err = "character that is not one cell wide on line 1" } } },
			load_with({ "art/wide.txt" })
		)
	end)

	t.it("keeps the good drawings next to a bad one and does not log the same file twice", function()
		n.exec_lua(function()
			_G.logo_write("ok.txt", "XXX")
		end)
		t.eq(
			{ { { 3, 1 } }, 1 },
			n.exec_lua(function()
				require("beast.libs.packer.config").setup({ install = { logos = { "art/none.txt", "art/ok.txt" } } })
				local install = require("beast.libs.packer.install")
				install.load_logos()
				local out = {}
				for _, l in ipairs(install.load_logos()) do
					table.insert(out, { l.width, l.height })
				end
				return { out, #_G.logo_warned }
			end)
		)
	end)

	t.describe("choose", function()
		local function choose_at(columns, lines)
			return n.exec_lua(function(cols, rows)
				vim.o.columns, vim.o.lines = cols, rows
				local install = require("beast.libs.packer.install")
				local picked = install.choose(install.load_logos())
				return picked and picked.width or false
			end, columns, lines)
		end

		t.it("picks the drawing by the terminal size now", function()
			t.eq(100, choose_at(130, 72))
			t.eq(50, choose_at(100, 45))
			t.eq(25, choose_at(60, 23))
			t.eq(20, choose_at(60, 20))
			t.eq(false, choose_at(60, 19))
		end)
	end)
end)
