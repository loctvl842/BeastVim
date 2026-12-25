local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- The install page with a tiny drawing and a recorded screen size. No wall clock: the spec calls tick() itself,
-- except where it says the timer does the work.
t.describe("packer install page", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			local root = vim.fn.tempname()
			vim.fn.mkdir(root .. "/art", "p")
			local function write(name, text)
				local f = assert(io.open(root .. "/art/" .. name, "w"))
				f:write(text)
				f:close()
			end
			write("big.txt", "XXXXXXXXXX\nXXXXXXXXXX\nXXXXXXXXXX\nXXXXXXXXXX\nXXXXXXXXXX\nXXXXXXXXXX") -- 10 x 6
			write("small.txt", "XXXXX\nXXXXX\nXXXXX") -- 5 x 3
			write("holes.txt", "X X\n   \nX X") -- 4 ink cells, spaces between
			vim.opt.runtimepath:prepend(root)
			_G.pg_highlights = {}
			package.loaded["beast"] = {
				apply_highlights = function(mod)
					table.insert(_G.pg_highlights, mod)
				end,
			}
			-- opens a page: `logos` are the files, `size` the screen
			_G.pg_open = function(logos, columns, lines, smoothing)
				vim.o.columns, vim.o.lines = columns, lines
				require("beast.libs.packer.config").setup({ install = { logos = logos, smoothing = smoothing or 1.0 } })
				require("beast.libs.packer.install").open()
			end
			_G.pg_floats = function()
				local out = {}
				for _, w in ipairs(vim.api.nvim_list_wins()) do
					local c = vim.api.nvim_win_get_config(w)
					if c.relative ~= "" then
						out[c.zindex] = { win = w, config = c }
					end
				end
				return out
			end
			_G.pg_main = function()
				return _G.pg_floats()[101]
			end
			-- every logo mark as { group, text under it }
			_G.pg_marks = function()
				local main = _G.pg_main()
				local buf = vim.api.nvim_win_get_buf(main.win)
				local ns = vim.api.nvim_create_namespace("beast_packer_install")
				local out = {}
				for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
					local group = m[4].hl_group
					if group:find("Logo") then
						local line = vim.api.nvim_buf_get_lines(buf, m[2], m[2] + 1, false)[1]
						table.insert(out, { group = group, text = line:sub(m[3] + 1, m[4].end_col), row = m[2], col = m[3] })
					end
				end
				return out
			end
			_G.pg_lines = function()
				return vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(_G.pg_main().win), 0, -1, false)
			end
		end)
	end)

	local function count(group)
		return n.exec_lua(function(g)
			local c = 0
			for _, m in ipairs(_G.pg_marks()) do
				if m.group == g then
					c = c + 1
				end
			end
			return c
		end, group)
	end

	t.it("opens a centered, borderless window sized to the drawing with the editor background, nothing focusable", function()
		-- small drawing 5 x 3 -> window 21 x 13 on a 100 x 40 screen
		t.eq(
			{ width = 21, height = 13, row = 13, col = 39, focusable = false, border = false, background = "Normal:Normal", floats = 1, current = 1000 },
			n.exec_lua(function()
				local before = vim.api.nvim_get_current_win()
				_G.pg_open({ "art/small.txt" }, 100, 40)
				local main = _G.pg_main().config
				local floats = 0
				for _ in pairs(_G.pg_floats()) do
					floats = floats + 1
				end
				return {
					width = main.width,
					height = main.height,
					row = main.row,
					col = main.col,
					focusable = main.focusable,
					border = type(main.border) == "table" and vim.tbl_contains(main.border, "─"),
					background = vim.wo[_G.pg_main().win].winhighlight,
					floats = floats,
					current = vim.api.nvim_get_current_win() == before and 1000 or 0,
				}
			end)
		)
	end)

	t.it("writes the drawing, then the percent and the caption", function()
		t.eq(
			{ "", "", "", "        XXXXX", "        XXXXX", "        XXXXX", "", "         0%", "", " Installing plugins", "", "", "" },
			n.exec_lua(function()
				_G.pg_open({ "art/small.txt" }, 100, 40)
				return _G.pg_lines()
			end)
		)
	end)

	t.it("applies the packer highlights itself before the first draw", function()
		t.eq(
			{ "beast.libs.packer.highlights" },
			n.exec_lua(function()
				_G.pg_open({ "art/small.txt" }, 100, 40)
				return _G.pg_highlights
			end)
		)
	end)

	t.it("defines the two logo groups from the palette", function()
		t.eq(
			{ true, true },
			n.exec_lua(function()
				local groups = require("beast.libs.packer.highlights").get()
				local p = Theme.get()
				return {
					groups.BeastPackerLogoDim.fg == p.dimmed3,
					groups.BeastPackerLogoFill.fg == p.accent3,
				}
			end)
		)
	end)

	local function sweep_to(percent)
		n.exec_lua(function(pc)
			local install = require("beast.libs.packer.install")
			install.set_target(pc)
			install.tick()
		end, percent)
	end

	t.it("at 0 every ink cell is dim", function()
		n.exec_lua(function()
			_G.pg_open({ "art/small.txt" }, 100, 40)
		end)
		t.eq({ 15, 0 }, { count("BeastPackerLogoDim"), count("BeastPackerLogoFill") })
	end)

	t.it("at 100 every ink cell is filled", function()
		n.exec_lua(function()
			_G.pg_open({ "art/small.txt" }, 100, 40)
		end)
		sweep_to(100)
		t.eq({ 0, 15 }, { count("BeastPackerLogoDim"), count("BeastPackerLogoFill") })
	end)

	t.it("in between, round(N x percent / 100) cells are filled, the nearest to the middle", function()
		n.exec_lua(function()
			_G.pg_open({ "art/small.txt" }, 100, 40)
		end)
		sweep_to(50) -- 15 cells -> 7.5 -> 8
		t.eq(8, count("BeastPackerLogoFill"))
		-- the middle of 5 x 3 is row 2, col 3: the first filled cells are on the middle row
		t.eq(
			{ "Fill", "Fill", "Fill", "Fill", "Fill" },
			n.exec_lua(function()
				local middle_row_marks = {}
				for _, m in ipairs(_G.pg_marks()) do
					if m.row == 4 then -- buffer line of drawing row 2
						table.insert(middle_row_marks, m.group:match("Logo(%a+)$"))
					end
				end
				return middle_row_marks
			end)
		)
	end)

	t.it("only marks characters of the drawing, never a space", function()
		t.eq(
			{ 4, true },
			n.exec_lua(function()
				_G.pg_open({ "art/holes.txt" }, 100, 40)
				require("beast.libs.packer.install").set_target(100)
				require("beast.libs.packer.install").tick()
				local marks = _G.pg_marks()
				local ok = true
				for _, m in ipairs(marks) do
					if m.text ~= "X" then
						ok = false
					end
				end
				return { #marks, ok }
			end)
		)
	end)

	t.it("the percent text follows the shown value, rounded", function()
		t.eq(
			{ "37%", "52%", "72%" },
			n.exec_lua(function()
				_G.pg_open({ "art/small.txt" }, 100, 40, 1.0)
				local install = require("beast.libs.packer.install")
				install.set_target(25)
				install.tick()
				require("beast.libs.packer.config").setup({ install = { logos = { "art/small.txt" }, smoothing = 0.25 } })
				install.set_target(72)
				install.tick() -- 36.75
				local at1 = vim.trim(_G.pg_lines()[8])
				for _ = 1, 2 do
					install.tick()
				end
				local at3 = vim.trim(_G.pg_lines()[8])
				for _ = 1, 20 do
					install.tick()
				end
				return { at1, at3, vim.trim(_G.pg_lines()[8]) }
			end)
		)
	end)

	t.it("a jump from 25 to 72 sweeps over several ticks, not at once", function()
		t.eq(
			{ 25, 37, 46, 52 },
			n.exec_lua(function()
				_G.pg_open({ "art/small.txt" }, 100, 40, 1.0)
				local install = require("beast.libs.packer.install")
				install.set_target(25)
				install.tick()
				require("beast.libs.packer.config").setup({ install = { logos = { "art/small.txt" }, smoothing = 0.25 } })
				install.set_target(72)
				local out = { math.floor(install.shown() + 0.5) }
				for _ = 1, 3 do
					install.tick()
					table.insert(out, math.floor(install.shown() + 0.5))
				end
				return out
			end)
		)
	end)

	t.it("the timer sweeps without anyone calling tick, and stops once it caught up", function()
		t.eq(
			{ true, true },
			n.exec_lua(function()
				local function timers()
					local c = 0
					vim.uv.walk(function(handle)
						if handle:get_type() == "timer" and handle:is_active() then
							c = c + 1
						end
					end)
					return c
				end
				local base = timers()
				_G.pg_open({ "art/small.txt" }, 100, 40, 0.5)
				require("beast.libs.packer.install").set_target(60)
				local reached = vim.wait(2000, function()
					return require("beast.libs.packer.install").shown() >= 60
				end, 10)
				vim.wait(300) -- a few more ticks would show a timer that keeps running
				local stopped = timers() == base
				return { reached, stopped }
			end)
		)
	end)

	t.it("a screen too small for any drawing shows the percent and the caption only", function()
		-- small drawing needs 23 columns and 15 lines
		t.eq(
			{ lines = { "", "              0%", "", "      Installing plugins", "" }, width = 30, height = 5, marks = 0 },
			n.exec_lua(function()
				_G.pg_open({ "art/small.txt" }, 40, 14)
				local c = _G.pg_main().config
				return { lines = _G.pg_lines(), width = c.width, height = c.height, marks = #_G.pg_marks() }
			end)
		)
	end)

	t.it("still works when no drawing is usable", function()
		t.eq(
			{ true, 5 },
			n.exec_lua(function()
				_G.pg_open({ "art/missing.txt" }, 100, 40)
				local install = require("beast.libs.packer.install")
				install.set_target(100)
				install.tick()
				return { vim.trim(_G.pg_lines()[2]) == "100%", #_G.pg_lines() }
			end)
		)
	end)

	t.it("a resize picks the other drawing and recenters", function()
		t.eq(
			{ { 26, 16, 12, 37 }, { 21, 13, 1, 2 } },
			n.exec_lua(function()
				-- big 10 x 6 needs 28 x 18, small 5 x 3 needs 23 x 15
				_G.pg_open({ "art/big.txt", "art/small.txt" }, 100, 40)
				local a = _G.pg_main().config
				local first = { a.width, a.height, a.row, a.col }
				vim.o.columns, vim.o.lines = 25, 16
				vim.api.nvim_exec_autocmds("VimResized", {})
				local b = _G.pg_main().config
				return { first, { b.width, b.height, b.row, b.col } }
			end)
		)
	end)

	t.it("opening twice keeps one page", function()
		t.eq(
			1,
			n.exec_lua(function()
				_G.pg_open({ "art/small.txt" }, 100, 40)
				require("beast.libs.packer.install").open()
				local c = 0
				for _ in pairs(_G.pg_floats()) do
					c = c + 1
				end
				return c
			end)
		)
	end)

	t.it("close leaves no window, no autocmd and a stopped timer", function()
		t.eq(
			{ is_open = false, floats = 0, group = false, shown_is_nil = true },
			n.exec_lua(function()
				_G.pg_open({ "art/small.txt" }, 100, 40)
				local install = require("beast.libs.packer.install")
				install.set_target(80)
				install.close()
				local floats = 0
				for _ in pairs(_G.pg_floats()) do
					floats = floats + 1
				end
				local group_ok = pcall(vim.api.nvim_get_autocmds, { group = "BeastPackerInstall" })
				vim.wait(100) -- a leftover timer would run into the closed page now
				return { is_open = install.is_open(), floats = floats, group = group_ok, shown_is_nil = install.shown() == nil }
			end)
		)
	end)

	t.it("a target set while no page is open is dropped when the next page opens", function()
		t.eq(
			{ 0, "0%" },
			n.exec_lua(function()
				local install = require("beast.libs.packer.install")
				install.set_target(40)
				_G.pg_open({ "art/small.txt" }, 100, 40)
				install.tick()
				return { install.shown(), vim.trim(_G.pg_lines()[8]) }
			end)
		)
	end)

	t.describe("finish", function()
		t.it("sweeps to 100 in several steps, then closes the page", function()
			t.eq(
				{ steps = true, closed = true, floats = 0 },
				n.exec_lua(function()
					_G.pg_open({ "art/small.txt" }, 100, 40, 0.5)
					local install = require("beast.libs.packer.install")
					local seen, closed_at = {}, nil
					local id = vim.api.nvim_create_autocmd("WinClosed", {
						callback = function()
							closed_at = closed_at or (seen[#seen] or 0)
						end,
					})
					local timer = vim.uv.new_timer()
					timer:start(0, 5, function() end) -- keeps the loop busy the way a real install does
					local original = install.tick
					install.tick = function()
						original()
						table.insert(seen, install.shown())
					end
					install.finish()
					timer:close()
					vim.api.nvim_del_autocmd(id)
					local floats = 0
					for _ in pairs(_G.pg_floats()) do
						floats = floats + 1
					end
					return { steps = #seen >= 3 and closed_at == 100, closed = not install.is_open(), floats = floats }
				end)
			)
		end)

		t.it("does nothing without a page", function()
			t.eq(
				true,
				n.exec_lua(function()
					require("beast.libs.packer.install").finish()
					return not require("beast.libs.packer.install").is_open()
				end)
			)
		end)
	end)
end)
