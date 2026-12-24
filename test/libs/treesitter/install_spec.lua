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
			---request writes `body` to the target file, a failed one leaves nothing.
			---@param ok boolean
			_G.stub_download = function(ok)
				vim.system = function(cmd, _, on_exit)
					local out
					for i, arg in ipairs(cmd) do
						if arg == "--output" then
							out = cmd[i + 1]
						end
					end
					if ok and out then
						vim.fn.writefile({ "; query" }, out)
					end
					vim.schedule(function()
						on_exit({ code = ok and 0 or 22, stdout = "", stderr = ok and "" or "404" })
					end)
					return {}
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
end)
