local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("statuscolumn ffi", function()
	t.before_each(h.clear)

	t.it("declares an Error as large as Neovim's", function()
		t.eq(
			true,
			n.exec_lua(function()
				require("beast.libs.statuscolumn.ffi").report() -- runs the cdef
				local ffi = require("ffi")
				-- { enum, char * }, padded to two pointers
				return ffi.sizeof("BeastStcError") == 2 * ffi.sizeof("void *")
			end)
		)
	end)

	t.it("returns nil for a window that does not exist", function()
		t.eq(
			true,
			n.exec_lua(function()
				local ffi = require("beast.libs.statuscolumn.ffi")
				return ffi.fold_info(99999, 1) == nil and ffi.fold_info(0, 1) ~= nil
			end)
		)
	end)
end)
