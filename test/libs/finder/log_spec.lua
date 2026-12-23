local gh = require("test.libs.finder.helpers.gh")
local gl = require("test.libs.finder.helpers.gl")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- The finder writes its failures and background work to the central log (`Log.get("finder")`).
-- `Log` is a no-op stub in specs, so each case installs a recording one in the child before the
-- module under test is first required (modules take their logger at the top of the file).

---@return { level: string, msg: string, ctx: table? }[]
local function entries()
	return n.exec_lua(function()
		return _G.entries
	end)
end

t.describe("finder log", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.entries = {}
			local function writer(level)
				return function(msg, ctx)
					_G.entries[#_G.entries + 1] = { level = level, msg = msg, ctx = ctx }
				end
			end
			_G.Log = {
				get = function()
					return { trace = writer("trace"), debug = writer("debug"), info = writer("info"), warn = writer("warn"), error = writer("error") }
				end,
			}
			_G.Toast = function() end
		end)
	end)

	t.it("records a failed GitHub request with its exit code and kind", function()
		gh.install()
		n.exec_lua(function()
			require("beast.libs.finder.source.gh.api").parse({ code = 1, stdout = "", stderr = "HTTP 401" }, "github.com")
		end)
		local logged = entries()
		t.eq(1, #logged)
		t.eq(
			{ "warn", "forge request failed", "github", 1, "auth" },
			{ logged[1].level, logged[1].msg, logged[1].ctx.src, logged[1].ctx.code, logged[1].ctx.kind }
		)
	end)

	t.it("records a failed GitLab request with its exit code and kind", function()
		gl.install()
		gl.set({ [gl.req("gitlab.com", "projects/o%2Fn/merge_requests")] = gl.http_error(404, "404 Project Not Found") })
		n.exec_lua(function()
			local api = require("beast.libs.finder.source.gl.api")
			local done
			api.search("mr", "o/n", {}, "gitlab.com", function()
				done = true
			end)
			vim.wait(1000, function()
				return done
			end)
		end)
		local logged = entries()[1]
		t.eq({ "warn", "forge request failed", "gitlab", 1, "not_found" }, { logged.level, logged.msg, logged.ctx.src, logged.ctx.code, logged.ctx.kind })
	end)

	t.it("records a failed login check, and nothing for a cancelled one", function()
		n.exec_lua(function()
			local function source(err)
				return require("beast.libs.finder.source.live").create({
					name = "GitHub",
					title = "Pull Requests",
					initial_query = "",
					debounce_ms = 0,
					check = function()
						return nil, err
					end,
					scope = function()
						return ""
					end,
					search = function()
						return { close = function() end }
					end,
				})
			end
			source(nil).check()
			source("Run `gh auth login` first").check()
		end)
		t.eq({ { level = "warn", msg = "source check failed", ctx = { src = "GitHub", err = "Run `gh auth login` first" } } }, entries())
	end)

	t.it("records a language server request that could not be built, with the whole error", function()
		n.exec_lua(function()
			vim.lsp.get_clients = function()
				return { { id = 1, offset_encoding = "utf-16" } }
			end
			vim.lsp.util.make_position_params = function()
				error("boom", 0)
			end
			require("beast.libs.finder.source.lsp")
				.create("textDocument/references", "References")
				.get({ cur_win = vim.api.nvim_get_current_win(), cwd = "/tmp" }, function() end)
		end)
		t.eq({ { level = "error", msg = "lsp request params failed", ctx = { src = "textDocument/references", err = "boom" } } }, entries())
	end)

	t.it("records an index build that fails, with the exit code", function()
		n.exec_lua(function()
			local done
			require("beast.libs.finder.source.live_grep.engine.index").build(
				"/nonexistent/finder-log-spec",
				{ max_files = 10, max_file_size = 1000 },
				function()
					done = true
				end
			)
			vim.wait(10000, function()
				return done
			end)
		end)
		local logged = entries()
		t.eq({ "index build started", "index build failed" }, { logged[1].msg, logged[2].msg })
		t.eq({ "/nonexistent/finder-log-spec", 1 }, { logged[2].ctx.path, logged[2].ctx.code })
	end)
end)
