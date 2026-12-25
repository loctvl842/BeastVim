local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- logo.lua is pure: parse a text drawing, find the middle, the fill order, how many cells are lit, which drawing fits.
t.describe("packer logo", function()
	t.before_each(h.clear)

	t.describe("parse", function()
		t.it("reads the ink of a drawing in reading order with 1-based row and col", function()
			t.eq(
				{ { 1, 2 }, { 2, 1 }, { 2, 3 } },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo").parse(" X\nX X")
					local out = {}
					for _, c in ipairs(logo.cells) do
						table.insert(out, { c.row, c.col })
					end
					return out
				end)
			)
		end)

		t.it("reports size and ink count; trailing spaces and blank lines are ignored", function()
			t.eq(
				{ width = 3, height = 2, n = 3, rows = { " X", "X X" } },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo").parse(" X  \nX X   \n   \n\n")
					return { width = logo.width, height = logo.height, n = logo.n, rows = logo.rows }
				end)
			)
		end)

		t.it("handles ragged rows", function()
			t.eq(
				{ 5, 3 },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo").parse("X\nXXXXX\nXX")
					return { logo.width, logo.height }
				end)
			)
		end)

		t.it("keeps the byte position of multibyte characters", function()
			t.eq(
				{ { 0, 3 }, { 3, 3 }, { 6, 3 } },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo").parse("█▀▄")
					local out = {}
					for _, c in ipairs(logo.cells) do
						table.insert(out, { c.byte, c.len })
					end
					return out
				end)
			)
		end)

		t.it("rejects a tab with its reason", function()
			t.eq(
				{ true, "tab character" },
				n.exec_lua(function()
					local logo, err = require("beast.libs.packer.logo").parse("X\tX")
					return { logo == nil, err }
				end)
			)
		end)

		t.it("rejects a character that is not one cell wide", function()
			t.eq(
				{ true, "character that is not one cell wide on line 2" },
				n.exec_lua(function()
					local logo, err = require("beast.libs.packer.logo").parse("XX\nX\u{1F43A}")
					return { logo == nil, err }
				end)
			)
		end)

		t.it("rejects a drawing with no ink and a missing input", function()
			t.eq(
				{ "no ink", "no ink", "no input" },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local _, e1 = logo.parse("")
					local _, e2 = logo.parse("   \n  ")
					local _, e3 = logo.parse(nil)
					return { e1, e2, e3 }
				end)
			)
		end)
	end)

	t.describe("center", function()
		t.it("is the middle of the rectangle around the ink", function()
			t.eq(
				{ 2, 3 },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local r, c = logo.center(logo.parse("X X X\n\nX X X"))
					return { r, c }
				end)
			)
		end)

		t.it("does not move when blank margins are added", function()
			t.eq(
				{ 0, 0 },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local a = logo.parse("XXX\nX X\nXXX")
					local b = logo.parse("\n\n      XXX\n      X X\n      XXX") -- 2 blank lines, 6 blank columns
					local ar, ac = logo.center(a)
					local br, bc = logo.center(b)
					return { br - ar - 2, bc - ac - 6 }
				end)
			)
		end)
	end)

	t.describe("order", function()
		t.it("visits every ink cell exactly once", function()
			t.eq(
				{ 9, 9 },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local l = logo.parse("XXX\nXXX\nXXX")
					local seen, count = {}, 0
					for _, c in ipairs(logo.order(l)) do
						seen[c.row * 10 + c.col] = true
						count = count + 1
					end
					return { vim.tbl_count(seen), count }
				end)
			)
		end)

		t.it("starts at the middle and never gets closer again", function()
			t.eq(
				{ true, { 2, 2 } },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local l = logo.parse("XXXXX\nXXXXX\nXXXXX")
					local cr, cc = logo.center(l)
					local last, ok = -1, true
					for _, c in ipairs(logo.order(l)) do
						local d = (c.col - cc) ^ 2 + (2 * (c.row - cr)) ^ 2
						if d < last then
							ok = false
						end
						last = d
					end
					local first = logo.order(l)[1]
					return { ok, { first.row, first.col - 1 } }
				end)
			)
		end)

		t.it("a row counts double: a cell one column away comes before a cell one row away", function()
			t.eq(
				{ { 2, 1 }, { 2, 3 }, { 1, 2 } },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local l = logo.parse(" X \nXXX\n X ")
					local o = logo.order(l)
					return { { o[2].row, o[2].col }, { o[3].row, o[3].col }, { o[4].row, o[4].col } }
				end)
			)
		end)

		t.it("breaks ties by row, then column, the same way every time", function()
			t.eq(
				{ { 1, 1 }, { 1, 3 }, { 3, 1 }, { 3, 3 } },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local l = logo.parse("X X\n\nX X")
					local out = {}
					for _, c in ipairs(logo.order(l)) do
						table.insert(out, { c.row, c.col })
					end
					return out
				end)
			)
		end)

		t.it("works for separate pieces and is cached", function()
			t.eq(
				{ 4, true },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local l = logo.parse("X     X\n\nX     X")
					return { #logo.order(l), logo.order(l) == logo.order(l) }
				end)
			)
		end)
	end)

	t.describe("lit_count", function()
		t.it("is 0 at 0 and all at 100", function()
			t.eq(
				{ 0, 7 },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local l = logo.parse("XXXXXXX")
					return { logo.lit_count(l, 0), logo.lit_count(l, 100) }
				end)
			)
		end)

		t.it("rounds N x percent / 100 to the nearest cell", function()
			t.eq(
				{ 1, 2, 3, 4, 5 },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local l = logo.parse("XXXXXXXXXX") -- 10 cells
					return {
						logo.lit_count(l, 14),
						logo.lit_count(l, 15),
						logo.lit_count(l, 25), -- 2.5 rounds up
						logo.lit_count(l, 35),
						logo.lit_count(l, 50),
					}
				end)
			)
		end)

		t.it("is clamped to 0..N", function()
			t.eq(
				{ 0, 3 },
				n.exec_lua(function()
					local logo = require("beast.libs.packer.logo")
					local l = logo.parse("XXX")
					return { logo.lit_count(l, -20), logo.lit_count(l, 250) }
				end)
			)
		end)
	end)

	t.describe("pick", function()
		-- Drawings of the real sizes: exact 100 x 56, compact 50 x 28 (the page needs 4 more columns and 9 more rows).
		local function pick_at(columns, lines)
			return n.exec_lua(function(cols, rows)
				local logo = require("beast.libs.packer.logo")
				local exact = logo.parse(("X"):rep(100) .. ("\n" .. ("X"):rep(100)):rep(55))
				local compact = logo.parse(("X"):rep(50) .. ("\n" .. ("X"):rep(50)):rep(27))
				local picked = logo.pick({ compact, exact }, cols, rows)
				return picked and picked.width or false
			end, columns, lines)
		end

		t.it("takes the exact drawing when the terminal is big enough", function()
			t.eq(100, pick_at(130, 70))
		end)

		t.it("needs exactly width + 4 columns and height + 9 rows", function()
			t.eq({ 100, 50, 50 }, { pick_at(104, 65), pick_at(103, 65), pick_at(104, 64) })
		end)

		t.it("takes the compact drawing on a medium terminal, wide but short too", function()
			t.eq({ 50, 50 }, { pick_at(100, 45), pick_at(200, 45) })
		end)

		t.it("takes none on a small terminal", function()
			t.eq({ false, false }, { pick_at(60, 20), pick_at(53, 40) })
		end)

		t.it("takes none for an empty list", function()
			t.eq(
				true,
				n.exec_lua(function()
					return require("beast.libs.packer.logo").pick({}, 300, 100) == nil
				end)
			)
		end)
	end)

	t.describe("the shipped drawings", function()
		local function shape(path)
			return n.exec_lua(function(p)
				local f = assert(io.open(p, "r"))
				local text = f:read("*a")
				f:close()
				local logo = require("beast.libs.packer.logo").parse(text)
				local allowed = true
				for _, row in ipairs(logo.rows) do
					if row:gsub("[█▀▄ ]", "") ~= "" then
						allowed = false
					end
				end
				return { logo.width, logo.height, allowed, logo.n > 0 }
			end, path)
		end

		t.it("assets/logo.txt is 100 x 56, only block characters and spaces", function()
			t.eq({ 100, 56, true, true }, shape("assets/logo.txt"))
		end)

		t.it("assets/logo-compact.txt is 50 x 28, only block characters and spaces", function()
			t.eq({ 50, 28, true, true }, shape("assets/logo-compact.txt"))
		end)

		t.it("assets/logo-braille.txt is 25 x 14 and is only braille dots and spaces", function()
			t.eq(
				{ 25, 14, true },
				n.exec_lua(function()
					local lines = vim.fn.readfile(vim.api.nvim_get_runtime_file("assets/logo-braille.txt", false)[1])
					local logo = require("beast.libs.packer.logo").parse(table.concat(lines, "\n"))
					local ok = true
					for _, l in ipairs(lines) do
						for _, c in ipairs(vim.fn.split(l, "\\zs")) do
							local cp = vim.fn.char2nr(c)
							if c ~= " " and (cp < 0x2801 or cp > 0x28FF) then
								ok = false
							end
						end
					end
					return { logo.width, logo.height, ok }
				end)
			)
		end)

		t.it("assets/logo-small.txt is 42 x 24, only block characters and spaces", function()
			t.eq({ 42, 24, true, true }, shape("assets/logo-small.txt"))
		end)
	end)
end)
