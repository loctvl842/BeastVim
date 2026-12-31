local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Parser and query installer (lua/beast/libs/treesitter/install.lua). Downloads are stubbed, so
-- the spec needs neither the network nor a compiler. Everything is written to a scratch directory.
t.describe("treesitter install", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			-- The harness data dir is shared between runs: use a fresh one so no earlier file hides a download.
			vim.env.XDG_DATA_HOME = vim.fn.tempname()
			---Stub the downloader. `ok` decides whether every request succeeds; a successful
			---request writes a query to `opts.outpath`, a failed one leaves nothing, as the real one does.
			---@param ok boolean
			---@param body? string The query text a successful request writes.
			_G.stub_download = function(ok, body)
				vim.net.request = function(_, opts, on_response)
					if ok then
						vim.fn.writefile({ body or "; query" }, opts.outpath)
					end
					vim.schedule(function()
						on_response(not ok and "Request failed with status 404" or nil, { status = ok and 200 or 404 })
					end)
				end
			end
			---Run `ensure_queries` and wait for the callback.
			---@param lang string
			---@return boolean changed
			_G.ensure = function(lang)
				local install = require("beast.libs.treesitter.install")
				local done, changed
				install.ensure_queries(lang, function(c)
					done, changed = true, c
				end)
				vim.wait(2000, function()
					return done
				end)
				return changed
			end
			_G.query_dir = function(lang)
				return require("beast.libs.treesitter.install").get_install_dir() .. "/queries/" .. lang
			end
		end)
	end)

	t.describe("ensure_queries", function()
		t.it("leaves no directory behind when upstream has no queries", function()
			t.eq(
				{ changed = false, exists = false },
				n.exec_lua(function()
					_G.stub_download(false)
					local changed = _G.ensure("not_a_lang_xyz")
					return { changed = changed, exists = vim.uv.fs_stat(_G.query_dir("not_a_lang_xyz")) ~= nil }
				end)
			)
		end)

		t.it("keeps the directory and reports a change when files were written", function()
			t.eq(
				{ changed = true, exists = true },
				n.exec_lua(function()
					_G.stub_download(true)
					local changed = _G.ensure("some_lang")
					return { changed = changed, exists = vim.uv.fs_stat(_G.query_dir("some_lang")) ~= nil }
				end)
			)
		end)
	end)

	-- Upstream queries track newer grammars than the parsers at hand (e.g. the `vim` parser
	-- bundled with Neovim), and a query that does not compile breaks every user of the language.
	t.describe("queries that do not fit the parser", function()
		t.it("are not installed", function()
			t.eq(
				{ changed = false, exists = false },
				n.exec_lua(function()
					_G.stub_download(true, "(no_such_node) @x")
					local changed = _G.ensure("vim")
					return { changed = changed, exists = vim.uv.fs_stat(_G.query_dir("vim")) ~= nil }
				end)
			)
		end)

		t.it("are removed when an earlier session left them on disk", function()
			t.eq(
				{ changed = true, stale = false, good = true },
				n.exec_lua(function()
					local dir = _G.query_dir("vim")
					vim.fn.mkdir(dir, "p")
					vim.fn.writefile({ "(no_such_node) @x" }, dir .. "/injections.scm")
					vim.fn.writefile({ "(comment) @comment" }, dir .. "/highlights.scm")
					_G.stub_download(false)
					local changed = _G.ensure("vim")
					return {
						changed = changed,
						stale = vim.uv.fs_stat(dir .. "/injections.scm") ~= nil,
						good = vim.uv.fs_stat(dir .. "/highlights.scm") ~= nil,
					}
				end)
			)
		end)

		t.it("are removed when ui2 starts, before any file is opened", function()
			t.eq(
				false,
				n.exec_lua(function()
					local dir = _G.query_dir("vim")
					vim.fn.mkdir(dir, "p")
					vim.fn.writefile({ "(no_such_node) @x" }, dir .. "/injections.scm")
					require("beast.libs.messages").setup({})
					vim.wait(2000, function()
						return not vim.uv.fs_stat(dir .. "/injections.scm")
					end)
					return vim.uv.fs_stat(dir .. "/injections.scm") ~= nil
				end)
			)
		end)
	end)

	t.describe("ensure_parser", function()
		t.before_each(function()
			n.exec_lua(function()
				-- Record what the lib says. Both stubs go in before the modules load: Log.get runs at the top of the file.
				_G.toasts, _G.logs, _G.notices, _G.requests = {}, {}, 0, 0
				_G.Toast = function(msg, level)
					table.insert(_G.toasts, { msg = msg, level = level })
				end
				local logger = {}
				for _, level in ipairs({ "trace", "debug", "info", "warn", "error" }) do
					logger[level] = function(msg, ctx)
						table.insert(_G.logs, { level = level, msg = msg, ctx = ctx })
					end
				end
				_G.Log.get = function()
					return logger
				end
				vim.notify = function()
					_G.notices = _G.notices + 1
				end
				vim.net.request = function(_, _, on_response)
					_G.requests = _G.requests + 1
					vim.schedule(function()
						on_response("Request failed with status 404", { status = 404 })
					end)
				end
				_G.install_fails = function(lang)
					local before = #_G.logs
					require("beast.libs.treesitter").ensure_parser(lang)
					vim.wait(2000, function()
						return #_G.logs >= before + 2
					end)
				end
			end)
		end)

		t.it("shows an info toast, then one warning toast without the raw error", function()
			t.eq(
				{
					{ msg = "Installing nolang parser...", level = vim.log.levels.INFO },
					{ msg = "Failed to install parser for 'nolang'", level = vim.log.levels.WARN },
				},
				n.exec_lua(function()
					_G.install_fails("nolang")
					return _G.toasts
				end)
			)
		end)

		t.it("logs the whole error once and never calls vim.notify", function()
			local res = n.exec_lua(function()
				_G.install_fails("nolang")
				return { logs = _G.logs, notices = _G.notices }
			end)
			t.eq(0, res.notices)
			t.eq({ level = "info", msg = "parser installing", ctx = { name = "nolang" } }, res.logs[1])
			t.eq("error", res.logs[2].level)
			t.eq("parser install failed", res.logs[2].msg)
			t.eq("nolang", res.logs[2].ctx.name)
			t.eq("Download failed: Request failed with status 404", res.logs[2].ctx.err)
		end)

		t.it("tries again when the same language is opened later", function()
			t.eq(
				2,
				n.exec_lua(function()
					_G.install_fails("nolang")
					_G.install_fails("nolang")
					return _G.requests
				end)
			)
		end)
	end)
end)
