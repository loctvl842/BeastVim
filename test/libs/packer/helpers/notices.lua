-- Records what the packer lib tells the user, so specs hold whichever channel it uses (Toast or vim.notify).
--
--   local notices = require("test.libs.packer.helpers.notices")
--   t.before_each(function() h.clear(); notices.install() end)
--
-- In the child Nvim it defines:
--   _G.notices            every recorded notice, { msg = string, level = integer, title = string|nil }
--   _G.problems(len?)     warnings and errors only, as { level = "WARN"|"ERROR", msg }, msg cut to `len` bytes
--   _G.problem_text(i)    the whole message of the i-th problem
-- Info notices (such as the "Loading <name>" Toast) are not problems.
local n = require("test.helper").n

local M = {}

function M.install()
	n.exec_lua(function()
		_G.notices = {}
		local function record(msg, level, opts)
			table.insert(_G.notices, { msg = tostring(msg), level = level, title = opts and opts.title })
		end
		vim.notify = record
		_G.Toast = record

		local names = { [vim.log.levels.ERROR] = "ERROR", [vim.log.levels.WARN] = "WARN" }
		local function raw_problems()
			return vim.tbl_filter(function(x)
				return x.level >= vim.log.levels.WARN
			end, _G.notices)
		end
		_G.problems = function(len)
			return vim.tbl_map(function(x)
				return { level = names[x.level], msg = len and x.msg:sub(1, len) or x.msg }
			end, raw_problems())
		end
		_G.problem_text = function(i)
			local x = raw_problems()[i]
			return x and x.msg
		end
	end)
end

return M
