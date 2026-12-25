local h = require("test.helper")
local notices = require("test.libs.packer.helpers.notices")
local t = require("test.testutil")
local n = h.n

t.describe("packer notice", function()
	t.before_each(function()
		h.clear()
		notices.install()
	end)

	t.it("shows the message as a Toast with the BeastVim title and the given level", function()
		t.eq(
			{ { msg = "hello", level = 3, title = "BeastVim" } },
			n.exec_lua(function()
				local toasted = {}
				_G.Toast = function(msg, level, opts)
					table.insert(toasted, { msg = msg, level = level, title = opts and opts.title })
				end
				require("beast.libs.packer.notice")("hello", vim.log.levels.WARN)
				return toasted
			end)
		)
	end)

	t.it("falls back to vim.notify while the Toast global does not exist yet", function()
		t.eq(
			{ { msg = "early", level = 4, title = "BeastVim" } },
			n.exec_lua(function()
				_G.Toast = nil
				local notified = {}
				vim.notify = function(msg, level, opts)
					table.insert(notified, { msg = msg, level = level, title = opts and opts.title })
				end
				require("beast.libs.packer.notice")("early", vim.log.levels.ERROR)
				return notified
			end)
		)
	end)

	t.it("reports a failing packer.lazy init that runs before Toast exists", function()
		t.eq(
			{ { level = "ERROR", msg = "Error in init for beast.libs.demo: " } },
			n.exec_lua(function()
				_G.Toast = nil
				package.preload["beast"] = function()
					return { apply_highlights = function() end }
				end
				require("beast.libs.packer").lazy("beast.libs.demo", {
					init = function()
						error("early boom")
					end,
				})
				return _G.problems(#"Error in init for beast.libs.demo: ")
			end)
		)
	end)
end)
