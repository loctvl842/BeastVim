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
		-- Recorded, and in place before the engine takes its logger.
		_G.errors = {}
		_G.Log.get = function()
			local function noop() end
			return {
				trace = noop,
				debug = noop,
				info = noop,
				warn = noop,
				error = function(message, context)
					_G.errors[#_G.errors + 1] = { message = message, err = context.err }
				end,
			}
		end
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
		---A loaded list of `count` items named `file<i>`.
		_G.load = function(count)
			_G.start()
			for i = 1, count do
				_G.cbs[#_G.cbs]({ idx = i, score = 0, text = "file" .. i })
			end
			_G.finish()
			_G.loaded()
		end
		---Wait for the load's scheduled last step too: it re-scores when a pattern is already typed.
		_G.loaded = function()
			_G.settled()
			FH.settle(100)
		end
		---Start scoring `pattern` over the loaded list.
		_G.score = function(pattern)
			_G.q.filter:update(pattern)
			_G.match.run(_G.q, _G.host)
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

		t.it("redraws at most once per frame while items stream in", function()
			t.eq(
				true,
				n.exec_lua(function()
					_G.start()
					local began = vim.uv.hrtime()
					for i = 1, 100 do
						_G.push({ "item" .. i })
						vim.wait(1)
					end
					local frames = (vim.uv.hrtime() - began) / 16e6
					-- A frame to spare on each side; unlimited, it redraws once per push.
					return _G.renders <= math.ceil(frames) + 2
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

	t.describe("cancelling while scoring", function()
		---Record how every scorer started from now on ends.
		local function record()
			n.exec_lua(function()
				_G.load(200000)
				_G.ends = {}
				local matcher = require("beast.libs.finder.matcher")
				local run = matcher.run
				matcher.run = function(...)
					local task = run(...)
					local index = #_G.ends + 1
					_G.ends[index] = "running"
					task:on_complete(function(err)
						_G.ends[index] = err or "finished"
					end)
					return task
				end
			end)
		end

		t.it("stops the scorer and renders, logs and toasts nothing more", function()
			record()
			t.eq(
				{ { "closed" }, 0, 0, 0 },
				n.exec_lua(function()
					_G.score("file1")
					_G.match.abort(_G.q)
					local renders = _G.renders
					FH.settle(500)
					return { _G.ends, _G.renders - renders, #_G.errors, #FH.toasts }
				end)
			)
		end)

		t.it("stops the scorer that a newer pattern replaces", function()
			record()
			t.eq(
				{ "closed", "finished" },
				n.exec_lua(function()
					_G.score("file1")
					_G.score("file2")
					_G.settled()
					FH.settle(100)
					return _G.ends
				end)
			)
		end)
	end)

	t.describe("when scoring fails", function()
		---A list whose second item cannot be scored: its text is not a string.
		local function fail()
			n.exec_lua(function()
				_G.start()
				_G.push({ "x1", "x2" })
				_G.finish()
				_G.loaded()
				-- After loading, so that only the scorer meets it.
				_G.q.items[2].text = 42
				_G.score("x")
				FH.wait(function()
					return #_G.errors > 0
				end, 2000)
				FH.settle(100)
			end)
		end

		t.it("logs it once, with the traceback", function()
			fail()
			t.eq(
				{ 1, "scoring failed", true },
				n.exec_lua(function()
					local first = _G.errors[1] or {}
					return { #_G.errors, first.message, (first.err or ""):find("stack traceback", 1, true) ~= nil }
				end)
			)
		end)

		t.it("says so once and stops matching", function()
			fail()
			t.eq(
				{ { "Search failed, see the log" }, false },
				n.exec_lua(function()
					return { FH.toasts, _G.q.matching }
				end)
			)
		end)

		t.it("is handled the same when it fails after the first slice", function()
			t.eq(
				{ 1, 1, false },
				n.exec_lua(function()
					_G.load(200000)
					_G.q.items[200000].text = 42
					_G.score("file")
					FH.wait(function()
						return #_G.errors > 0
					end, 5000)
					FH.settle(100)
					return { #_G.errors, #FH.toasts, _G.q.matching }
				end)
			)
		end)

		t.it("scores again at the next pattern", function()
			fail()
			t.eq(
				{ "x1" },
				n.exec_lua(function()
					_G.q.items[2].text = "other"
					_G.score("x1")
					_G.settled()
					return _G.names()
				end)
			)
		end)
	end)

	t.describe("scoring started inside another task", function()
		t.it("goes on when that task is closed", function()
			t.eq(
				{ false, 1000 },
				n.exec_lua(function()
					_G.load(200000)
					local function scores_then_waits()
						_G.score("file")
						vim.async.sleep(10000)
					end
					local outer = vim.async.run(scores_then_waits)
					outer:close()
					_G.settled()
					return { _G.q.matching, #_G.q.matched }
				end)
			)
		end)
	end)

	t.describe("with nothing else waking the editor", function()
		t.it("finishes scoring a large list", function()
			n.exec_lua(function()
				_G.load(200000)
				_G.score("file1")
			end)
			-- Deliberately sleep, see below.
			vim.uv.sleep(3000)
			t.eq(
				false,
				n.exec_lua(function()
					return _G.q.matching
				end)
			)
		end)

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
