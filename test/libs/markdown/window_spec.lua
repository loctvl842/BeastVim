local t = require("test.testutil")
local n = require("test.helper").n
local m = require("test.libs.markdown.helper")

local OPTS = "return { vim.wo.linebreak, vim.wo.conceallevel, vim.wo.concealcursor, vim.wo.breakindentopt }"

t.describe("markdown window options", function()
	local file

	t.before_each(function()
		m.clear()
		file = n.exec_lua(function()
			-- the order of the real editor: the ftplugin's FileType handler runs before the lib's
			vim.cmd("filetype plugin on")
			---@diagnostic disable-next-line: different-requires
			require("beast.libs.markdown").setup()
			local path = vim.fn.tempname() .. ".md"
			vim.fn.writefile({ "**a**" }, path)
			return path
		end)
	end)

	local function exec(cmd)
		n.exec_lua("vim.cmd(...)", cmd)
	end

	for _, drop in ipairs({ "bdelete", "bunload", "bwipeout" }) do
		t.it("are applied again after :" .. drop, function()
			exec("edit " .. file)
			local drawn = n.exec_lua(OPTS)
			exec("enew | " .. drop .. " " .. file .. " | edit " .. file)
			t.eq(drawn, n.exec_lua(OPTS))
		end)
	end

	t.it("are put back in every window that showed the file", function()
		local before = n.exec_lua(OPTS)
		exec("edit " .. file)
		exec("split | tab split")
		exec("set filetype=text")
		t.eq(
			{ before, before, before },
			n.exec_lua(function(script)
				return vim.tbl_map(function(win)
					return vim.api.nvim_win_call(win, loadstring(script))
				end, vim.api.nvim_list_wins())
			end, OPTS)
		)
	end)

	t.it("do not leave the markdown formatlistpat behind", function()
		local before = n.exec_lua("return vim.go.formatlistpat")
		exec("edit " .. file)
		exec("set filetype=text")
		t.eq(before, n.exec_lua("return vim.bo.formatlistpat"))
	end)

	t.it("are remembered per window: one does not get another's back", function()
		local got = n.exec_lua(function(path)
			vim.cmd("noautocmd edit " .. path)
			local a = vim.api.nvim_get_current_win()
			vim.cmd("noautocmd vsplit")
			local b = vim.api.nvim_get_current_win()
			vim.wo[a][0].linebreak, vim.wo[a][0].conceallevel = false, 0
			vim.wo[b][0].linebreak, vim.wo[b][0].conceallevel = true, 1
			local function read()
				return { vim.wo[a].linebreak, vim.wo[a].conceallevel, vim.wo[b].linebreak, vim.wo[b].conceallevel }
			end
			local before = read()
			vim.bo.filetype = "markdown"
			vim.bo.filetype = "text"
			return { before, read() }
		end, file)
		t.eq(got[1], got[2])
	end)
end)
