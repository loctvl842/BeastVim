local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("statusline engine", function()
	t.before_each(h.clear)

	t.describe("assemble", function()
		t.it("wraps highlighted fragments, leaves plain ones bare and joins components with the separator", function()
			t.eq(
				"%#Comment#a%*b | %#Comment#c%*",
				n.exec_lua(function()
					local util = require("beast.libs.statusline.util")
					local items = {
						{ spec = {}, fragments = { { text = "a", hl = "Comment" }, { text = "b" } } },
						{ spec = {}, fragments = { { text = "c", hl = "Comment" } } },
					}
					return util.assemble(items, " | ")
				end)
			)
		end)

		t.it("shows a percent sign literally", function()
			local r = n.exec_lua(function()
				local util = require("beast.libs.statusline.util")
				local text = util.assemble({ { spec = {}, fragments = { { text = "fix/100%x" } } } }, " ")
				local ok, evaluated = pcall(vim.api.nvim_eval_statusline, text, {})
				return { text = text, ok = ok, shown = ok and evaluated.str or evaluated }
			end)
			t.eq("fix/100%%x", r.text)
			t.eq(true, r.ok)
			t.eq("fix/100%x", r.shown)
		end)
	end)

	t.describe("truncate.fit", function()
		t.it("drops the lowest priority first, keeps region order, and does nothing when everything fits", function()
			local r = n.exec_lua(function()
				local truncate = require("beast.libs.statusline.truncate")
				local function item(text, priority)
					return { spec = { priority = priority }, fragments = { { text = text, width = #text } } }
				end
				local function names(items)
					local out = {}
					for _, it in ipairs(items) do
						out[#out + 1] = it.fragments[1].text
					end
					return table.concat(out, ",")
				end
				local function regions()
					return {
						left = { item("aaaa", 90), item("bbbb", 10) },
						center = {},
						right = { item("cccc", 50), item("dddd", 70) },
					}
				end
				local roomy = truncate.fit(regions(), 100, " ", 50)
				local tight = truncate.fit(regions(), 14, " ", 50)
				return {
					roomy = names(roomy.left) .. "|" .. names(roomy.right),
					tight = names(tight.left) .. "|" .. names(tight.right),
				}
			end)
			t.eq("aaaa,bbbb|cccc,dddd", r.roomy)
			-- 16 cells of text + separators do not fit in 14: the priority-10 item ("bbbb") goes first.
			t.eq("aaaa|cccc,dddd", r.tight)
		end)
	end)

	t.describe("component cache", function()
		t.it("runs an event-gated provider once until its event fires, per buffer for scope = buffer", function()
			local r = n.exec_lua(function()
				local stl = require("beast.libs.statusline")
				local calls = 0
				stl.setup({
					left = {
						{
							update = { "User SpecStatuslineTick" },
							scope = "global",
							provider = function()
								calls = calls + 1
								return { { text = "v" .. calls } }
							end,
						},
					},
				})
				local first = stl.render()
				local again = stl.render()
				local before_event = calls
				vim.api.nvim_exec_autocmds("User", { pattern = "SpecStatuslineTick" })
				local after = stl.render()
				return { first = first, again = again, before_event = before_event, after = after, calls = calls }
			end)
			t.eq(r.first, r.again)
			t.eq(1, r.before_event)
			t.eq(2, r.calls)
			t.eq(true, r.after:find("v2", 1, true) ~= nil)
		end)

		t.it("keeps one result per buffer for scope = buffer", function()
			local r = n.exec_lua(function()
				local stl = require("beast.libs.statusline")
				local calls = 0
				stl.setup({
					left = {
						{
							update = { "User SpecStatuslineTick" },
							scope = "buffer",
							provider = function(ctx)
								calls = calls + 1
								return { { text = "b" .. ctx.bufnr } }
							end,
						},
					},
				})
				local buf1 = vim.api.nvim_get_current_buf()
				stl.render()
				stl.render()
				local calls_one_buffer = calls
				vim.cmd("enew")
				local buf2 = vim.api.nvim_get_current_buf()
				local second = stl.render()
				return { calls_one_buffer = calls_one_buffer, calls = calls, second = second, buf2 = buf2, buf1 = buf1 }
			end)
			t.eq(1, r.calls_one_buffer)
			t.eq(2, r.calls)
			t.eq(true, r.second:find("b" .. r.buf2, 1, true) ~= nil)
		end)

		t.it("measures width on the raw text, not on the escaped one", function()
			local r = n.exec_lua(function()
				local stl = require("beast.libs.statusline")
				local seen
				stl.setup({
					left = {
						{
							priority = 50,
							provider = function()
								seen = { text = "100%" }
								return { seen }
							end,
						},
					},
				})
				stl.render()
				return seen.width
			end)
			t.eq(4, r)
		end)
	end)

	t.describe("highlight groups of cached components", function()
		t.it("are re-created with the new colors after a colorscheme refresh", function()
			local r = n.exec_lua(function()
				local stl = require("beast.libs.statusline")
				local hlgroup = require("beast.libs.statusline.hlgroup")
				stl.setup({
					left = {
						{
							update = { "User SpecStatuslineTick" },
							provider = function()
								return { { text = "x", hl = { fg = "#112233" } } }
							end,
						},
					},
				})
				local function fg()
					local group = stl.render():match("%%#(BeastStl_[%w_]+)#")
					return vim.api.nvim_get_hl(0, { name = group }).fg
				end
				local first = fg()
				hlgroup.clear_all() -- what a :colorscheme change does (statusline/highlights.lua post_apply)
				return { first = first, after = fg() }
			end)
			t.eq(0x112233, r.first)
			t.eq(0x112233, r.after)
		end)
	end)

	t.describe("a branch name with a percent sign", function()
		t.it("renders the git_branch component without breaking the bar", function()
			local r = n.exec_lua(function()
				local base = vim.fn.resolve(vim.fn.tempname())
				vim.fn.mkdir(base, "p")
				local function git(...)
					local out = vim.fn.system({ "git", "-C", base, "-c", "user.name=t", "-c", "user.email=t@t", ... })
					assert(vim.v.shell_error == 0, out)
				end
				git("init", "-q", "-b", "fix/100%x")
				vim.fn.writefile({ "x" }, base .. "/f")
				git("add", ".")
				git("commit", "-qm", "i")
				vim.cmd.edit(base .. "/f")
				local stl = require("beast.libs.statusline")
				stl.setup({ left = { require("beast.libs.statusline.components.git_branch") } })
				local ok, evaluated =
					pcall(vim.api.nvim_eval_statusline, "%!v:lua.require'beast.libs.statusline'.render()", { winid = vim.api.nvim_get_current_win() })
				vim.fn.delete(base, "rf")
				return { ok = ok, shown = ok and evaluated.str or evaluated }
			end)
			t.eq(true, r.ok)
			t.eq(true, r.shown:find("fix/100%x", 1, true) ~= nil)
		end)
	end)
end)
