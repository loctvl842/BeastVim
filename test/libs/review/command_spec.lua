local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("review commands", function()
	t.before_each(function()
		h.clear()
		-- Keep every file this spec writes out of the real state and ~/.claude dirs.
		n.exec_lua(function()
			local root = vim.fn.tempname()
			vim.fn.mkdir(root, "p")
			vim.env.XDG_STATE_HOME = root .. "/state"
			vim.env.CLAUDE_CONFIG_DIR = root .. "/claude"
			_G.root = root
			_G.toasts = {}
			_G.Toast = function(msg)
				table.insert(_G.toasts, msg)
			end
			require("beast.command").setup()
			require("beast.libs.review").setup({ enabled = false })
		end)
	end)

	t.after_each(function()
		n.exec_lua(function()
			require("beast.libs.review").stop()
			vim.fn.delete(_G.root, "rf")
		end)
	end)

	local function complete(line)
		return n.exec_lua(function(l)
			return vim.fn.getcompletion(l, "cmdline")
		end, line)
	end

	t.it("registers its actions under :Beast review", function()
		t.eq({ "propose", "start", "status", "stop" }, complete("Beast review "))
	end)

	t.it("completes file names after propose", function()
		local dir = n.exec_lua(function()
			local d = _G.root .. "/files"
			vim.fn.mkdir(d, "p")
			vim.fn.writefile({ "x" }, d .. "/proposal.lua")
			return d
		end)
		t.eq({ dir .. "/proposal.lua" }, complete("Beast review propose " .. dir .. "/prop"))
	end)

	t.it("start and stop drive the review host", function()
		n.exec_lua(function()
			vim.cmd("Beast review start")
		end)
		t.eq(
			true,
			n.exec_lua(function()
				return require("beast.libs.review").status().running
			end)
		)
		n.exec_lua(function()
			vim.cmd("Beast review stop")
		end)
		t.eq(
			false,
			n.exec_lua(function()
				return require("beast.libs.review").status().running
			end)
		)
	end)
end)
