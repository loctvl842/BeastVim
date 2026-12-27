local h = require("test.helper")
local t = require("test.testutil")
local n = h.n
local F = require("test.libs.finder.helpers.finder")

-- The match pipeline's background work: taking items from a source and scoring them
-- (docs/dev-specs/async-nvim-013.md).

---Child globals: a source the spec drives by hand (`_G.cbs[i]` is the callback of the i-th load),
---a host that counts renders, and the engine.
local function setup()
	F.setup()
	n.exec_lua(function()
		_G.match = require("beast.libs.finder.pipeline.match")
		_G.cbs = {}
		_G.renders = 0
		_G.host = require("beast.libs.finder.host").headless({
			render = function()
				_G.renders = _G.renders + 1
			end,
		})
		_G.start = function(opts)
			local source = {
				async = true,
				live = false,
				get = function(_, cb)
					_G.cbs[#_G.cbs + 1] = cb
				end,
			}
			_G.q = require("beast.libs.finder.query")(source, vim.tbl_extend("keep", opts or {}, { cwd = "/tmp" }))
			_G.match.start(_G.q, _G.host)
		end
		---Deliver the named items to load `load` (the latest when omitted).
		_G.push = function(names, load)
			for _, name in ipairs(names) do
				_G.cbs[load or #_G.cbs]({ idx = #_G.q.items + 1, score = 0, text = name })
			end
		end
		_G.finish = function()
			_G.cbs[#_G.cbs](nil)
		end
		_G.names = function()
			return vim.tbl_map(function(item)
				return item.text
			end, _G.q.matched)
		end
		_G.settled = function()
			return FH.wait(function()
				return not _G.q.loading and not _G.q.matching
			end, 2000)
		end
	end)
end

t.describe("finder background work", function()
	t.before_each(setup)

	t.describe("loading with an empty prompt", function()
		t.it("shows the items delivered so far", function()
			t.eq(
				{ { "a", "b" }, 2, true },
				n.exec_lua(function()
					_G.start()
					_G.push({ "a", "b" })
					FH.wait(function()
						return #_G.q.matched == 2
					end, 2000)
					return { _G.names(), _G.q.total, _G.q.loading }
				end)
			)
		end)

		t.it("grows with the next batch", function()
			t.eq(
				{ { "a", "b", "c" }, 3 },
				n.exec_lua(function()
					_G.start()
					_G.push({ "a", "b" })
					FH.wait(function()
						return #_G.q.matched == 2
					end, 2000)
					_G.push({ "c" })
					FH.wait(function()
						return #_G.q.matched == 3
					end, 2000)
					return { _G.names(), _G.q.total }
				end)
			)
		end)

		t.it("keeps only `limit` items in matched and counts them all", function()
			t.eq(
				{ { "a", "b" }, 4 },
				n.exec_lua(function()
					_G.start({ limit = 2 })
					_G.push({ "a", "b", "c", "d" })
					_G.finish()
					_G.settled()
					return { _G.names(), _G.q.total }
				end)
			)
		end)

		t.it("ignores a second end of stream", function()
			t.eq(
				{ 0, 1 },
				n.exec_lua(function()
					_G.start()
					_G.push({ "a" })
					_G.finish()
					_G.settled()
					FH.settle(100)
					local renders = _G.renders
					_G.finish()
					FH.settle(100)
					return { _G.renders - renders, _G.q.total }
				end)
			)
		end)
	end)

	t.describe("a pattern typed while loading", function()
		t.it("ends with the matches of every item", function()
			t.eq(
				{ { "x1", "x2" }, 2 },
				n.exec_lua(function()
					_G.start()
					_G.push({ "x1", "other" })
					_G.q.filter:update("x")
					_G.match.run(_G.q, _G.host)
					_G.push({ "x2" })
					_G.finish()
					_G.settled()
					local names = _G.names()
					table.sort(names)
					return { names, _G.q.total }
				end)
			)
		end)
	end)

	t.describe("reload", function()
		t.it("drops what the older load still delivers", function()
			t.eq(
				{ { "new" }, 1 },
				n.exec_lua(function()
					_G.start()
					_G.push({ "old" })
					_G.match.reload(_G.q, _G.host)
					_G.push({ "stale" }, 1)
					_G.push({ "new" })
					_G.finish()
					_G.settled()
					return { _G.names(), _G.q.total }
				end)
			)
		end)
	end)

	t.describe("with nothing else waking the editor", function()
		t.it("finishes loading a large list", function()
			n.exec_lua(function()
				local items = {}
				for i = 1, 200000 do
					items[i] = { idx = i, score = 0, text = "file" .. i }
				end
				_G.start()
				for i = 1, #items do
					_G.cbs[1](items[i])
				end
				_G.cbs[1](nil)
			end)
			-- Deliberately sleep here and send the child nothing: a `vim.wait` in the child would wake
			-- its event loop and hide a stall.
			vim.uv.sleep(2000)
			-- `renders` shows the scheduled end of the load ran too.
			t.eq(
				{ false, 1000, true },
				n.exec_lua(function()
					return { _G.q.loading, #_G.q.matched, _G.renders > 0 }
				end)
			)
		end)
	end)
end)
