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
			-- the non-blank lines, trimmed
			_G.pg_text = function()
				return vim.tbl_map(
					vim.trim,
					vim.tbl_filter(function(l)
						return vim.trim(l) ~= ""
					end, _G.pg_lines())
				)
			end
			-- the percent on the page, e.g. "52%"
			_G.pg_pct = function()
				for _, l in ipairs(_G.pg_lines()) do
					if vim.trim(l):match("^%d+%%$") then
						return vim.trim(l)
					end
				end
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

	t.it("opens a borderless full-screen window (above the command line) with the editor background, nothing focusable", function()
		-- a 100 x 40 screen minus the command line
		t.eq(
			{ width = 100, height = 39, row = 0, col = 0, focusable = false, border = false, background = "Normal:Normal", floats = 1, current = 1000 },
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

	t.it("centers the drawing, then the percent and the caption, in the middle of the screen", function()
		-- screen 100 x 39 above the command line; block of 1 + 3 + 1 + 1 + 1 + 1 + 1 + 1 + 1 = 11 rows -> 14 blank rows above
		t.eq(
			{ string.rep(" ", 47) .. "XXXXX", 15, { "XXXXX", "XXXXX", "XXXXX", "0%", "Installing plugins" } },
			n.exec_lua(function()
				_G.pg_open({ "art/small.txt" }, 100, 40)
				local lines = _G.pg_lines()
				local first_row
				for i, l in ipairs(lines) do
					if l:find("X", 1, true) and not first_row then
						first_row = i - 1
					end
				end
				return { lines[first_row + 1], first_row, _G.pg_text() }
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
					if m.row == 16 then -- buffer line of drawing row 2 (the block starts at 14, 1 blank above the drawing)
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
				local at1 = _G.pg_pct()
				for _ = 1, 2 do
					install.tick()
				end
				local at3 = _G.pg_pct()
				for _ = 1, 20 do
					install.tick()
				end
				return { at1, at3, _G.pg_pct() }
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
		-- small drawing needs 9 columns and 12 lines
		t.eq(
			{ text = { "0%", "Installing plugins" }, width = 70, height = 10, marks = 0 },
			n.exec_lua(function()
				_G.pg_open({ "art/small.txt" }, 70, 11)
				local c = _G.pg_main().config
				return { text = _G.pg_text(), width = c.width, height = c.height, marks = #_G.pg_marks() }
			end)
		)
	end)

	t.it("still works when no drawing is usable", function()
		t.eq(
			{ "100%", 39 },
			n.exec_lua(function()
				_G.pg_open({ "art/missing.txt" }, 100, 40)
				local install = require("beast.libs.packer.install")
				install.set_target(100)
				install.tick()
				return { _G.pg_pct(), #_G.pg_lines() }
			end)
		)
	end)

	t.it("a resize picks the other drawing and refits the window", function()
		t.eq(
			{ { 100, 39, 60 }, { 25, 12, 15 } },
			n.exec_lua(function()
				-- big 10 x 6 needs 14 x 15, small 5 x 3 needs 9 x 12
				_G.pg_open({ "art/big.txt", "art/small.txt" }, 100, 40)
				local a = _G.pg_main().config
				local first = { a.width, a.height, #_G.pg_marks() }
				vim.o.columns, vim.o.lines = 25, 13
				vim.api.nvim_exec_autocmds("VimResized", {})
				vim.wait(500, function()
					return _G.pg_main().config.width == 25
				end)
				local b = _G.pg_main().config
				return { first, { b.width, b.height, #_G.pg_marks() } }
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
				return { install.shown(), _G.pg_pct() }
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

		-- finish with a UI attached; `done` counts on_done calls
		local function finish_interactive()
			n.exec_lua(function()
				_G.pg_open({ "art/small.txt" }, 100, 40, 1.0)
				local install = require("beast.libs.packer.install")
				install.interactive = function()
					return true
				end
				_G.pg_done = 0
				install.finish(function()
					_G.pg_done = _G.pg_done + 1
				end)
			end)
		end

		t.it("with a UI it shows the wish and keeps the page open and focused, without blocking", function()
			finish_interactive()
			t.eq(
				{
					text = {
						"XXXXX",
						"XXXXX",
						"XXXXX",
						"100%",
						"Plugins installed",
						"May your startup be fast and your bugs be few.",
						"Press Enter to continue",
					},
					open = true,
					focused = true,
					done = 0,
				},
				n.exec_lua(function()
					local install = require("beast.libs.packer.install")
					return {
						text = _G.pg_text(),
						open = install.is_open(),
						focused = vim.api.nvim_get_current_win() == _G.pg_main().win,
						done = _G.pg_done,
					}
				end)
			)
		end)

		t.it("Enter is the only mapping of the page: every other key is plain Neovim", function()
			finish_interactive()
			t.eq(
				{ "<CR>" },
				n.exec_lua(function()
					local buf = vim.api.nvim_win_get_buf(_G.pg_main().win)
					return vim.tbl_map(function(m)
						return m.lhs
					end, vim.api.nvim_buf_get_keymap(buf, "n"))
				end)
			)
		end)

		t.it("Enter closes the page and opens what finish was given, once", function()
			finish_interactive()
			t.eq(
				{ open = false, floats = 0, done = 1 },
				n.exec_lua(function()
					vim.api.nvim_feedkeys(vim.keycode("<CR>"), "x", false)
					local floats = 0
					for _ in pairs(_G.pg_floats()) do
						floats = floats + 1
					end
					return { open = require("beast.libs.packer.install").is_open(), floats = floats, done = _G.pg_done }
				end)
			)
		end)

		t.it("closing the page window by hand also moves on, once", function()
			finish_interactive()
			t.eq(
				{ open = false, done = 1 },
				n.exec_lua(function()
					vim.api.nvim_win_close(_G.pg_main().win, true)
					vim.wait(500, function()
						return _G.pg_done > 0
					end)
					vim.wait(50)
					return { open = require("beast.libs.packer.install").is_open(), done = _G.pg_done }
				end)
			)
		end)

		t.it("takes the keyboard back when startup is over", function()
			finish_interactive()
			t.eq(
				true,
				n.exec_lua(function()
					vim.cmd("topleft new") -- something else took focus during the rest of startup
					vim.api.nvim_exec_autocmds("VimEnter", {})
					return vim.wait(500, function()
						return vim.api.nvim_get_current_win() == _G.pg_main().win
					end)
				end)
			)
		end)

		t.it("without a UI it closes right after the sweep and moves on at once", function()
			t.eq(
				{ false, 1 },
				n.exec_lua(function()
					_G.pg_open({ "art/small.txt" }, 100, 40, 1.0)
					local install = require("beast.libs.packer.install")
					local done = 0
					install.finish(function()
						done = done + 1
					end)
					return { install.is_open(), done }
				end)
			)
		end)

		t.it("a VimResized on the finished page refits it right away", function()
			finish_interactive()
			t.eq(
				{ 25, 12, 15 },
				n.exec_lua(function()
					vim.o.columns, vim.o.lines = 25, 13
					vim.api.nvim_exec_autocmds("VimResized", {})
					vim.wait(500, function()
						return _G.pg_main().config.width == 25
					end)
					local c = _G.pg_main().config
					return { c.width, c.height, #_G.pg_marks() }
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
