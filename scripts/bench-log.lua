-- =========================================================================
-- Bench: Beast Log lib
-- =========================================================================
-- Headless benchmark for `lua/beast/libs/log`.
--
--   * Run as: nvim --clean --headless -l scripts/bench-log.lua
--   * Final stdout line begins with `BENCH ` and includes name=log, the metrics and status.
--   * Exit code: 0 PASS, 1 FAIL (threshold), 2 setup error.
--
-- What it pins, because libs will call `log.*` from everywhere:
--   suppressed  a call below the logger's level (the common case): no I/O, no allocation
--   written     a short entry with context: call site lookup + one write + flush
--   long        a 100 KB entry: one fs_write, not cut
--   setup       Log.setup on the startup path (probe, start line)
--   stall       longest main-loop gap while a 6 MB log is rotated (copy and gzip are async)
-- =========================================================================

local FAIL_SUPPRESSED_NS = 500
local FAIL_WRITTEN_US = 50
local FAIL_LONG_US = 2000
local FAIL_SETUP_US = 2000
local FAIL_STALL_MS = 20
local WARN_STALL_MS = 5

-- A suppressed call has no side effects, so the JIT can delete it from a tight loop and report
-- ~0 ns. Measure the interpreter instead: a pessimistic bound for what real call sites cost.
jit.off()

vim.opt.runtimepath:prepend(vim.fn.getcwd())
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

-- A private state dir: the bench must not touch the real beast.log.
local state = vim.fn.tempname()
vim.env.XDG_STATE_HOME = state
vim.env.BEAST_LOG = nil -- a user's BEAST_LOG would change what is measured

local ok, Log = pcall(require, "beast.libs.log")
if not ok then
	print("BENCH name=log status=ERROR setup=" .. tostring(Log))
	os.exit(2)
end
local config = require("beast.libs.log.config")

local uv = vim.uv

---@param fn fun(): number
---@param runs integer
---@return number median
local function median(fn, runs)
	local samples = {}
	for i = 1, runs do
		samples[i] = fn()
	end
	table.sort(samples)
	return samples[math.ceil(#samples / 2)]
end

---Median time of `fn` over `runs` batches of `iterations`, in nanoseconds per call.
local function per_call_ns(fn, iterations, runs)
	return median(function()
		local start = uv.hrtime()
		for _ = 1, iterations do
			fn()
		end
		return (uv.hrtime() - start) / iterations
	end, runs)
end

-- ---------------------------------------------------------------------------
-- setup
-- ---------------------------------------------------------------------------
local setup_ns = median(function()
	local start = uv.hrtime()
	Log.setup({ rotate = false })
	return uv.hrtime() - start
end, 9)

-- ---------------------------------------------------------------------------
-- suppressed / written / long
-- ---------------------------------------------------------------------------
Log.setup({ rotate = false, spam = { burst = 0 } })
local log = Log.get("bench")
local suppressed_ns = per_call_ns(function()
	log.debug("suppressed", { n = 1 })
end, 200000, 5)

local written_ns = per_call_ns(function()
	log.info("written", { src = "git_files", n = 120, ms = 3 })
end, 5000, 5)

local big = string.rep("x", 100000)
local long_ns = per_call_ns(function()
	log.error("long", { err = big })
end, 50, 5)

-- ---------------------------------------------------------------------------
-- rotation stall
-- ---------------------------------------------------------------------------
Log.setup({ rotate = false, rotate_size = 1024 * 1024 })
local f = assert(io.open(config.path, "w"))
local line = ("padding line for the rotation bench\n"):rep(1000)
for _ = 1, 170 do
	f:write(line)
end
f:close()

local worst, last = 0, uv.hrtime()
local timer = assert(uv.new_timer())
timer:start(1, 1, function()
	local now = uv.hrtime()
	worst = math.max(worst, (now - last) / 1e6)
	last = now
end)
local finished
require("beast.libs.log.rotate").run(Log.get("log"), function()
	finished = true
end)
vim.wait(20000, function()
	return finished
end, 1)
timer:close()
vim.fn.delete(state, "rf")

-- ---------------------------------------------------------------------------
-- report
-- ---------------------------------------------------------------------------
local setup_us, written_us, long_us = setup_ns / 1000, written_ns / 1000, long_ns / 1000
print(("suppressed call : %7.0f ns   (fail > %d, interpreter)"):format(suppressed_ns, FAIL_SUPPRESSED_NS))
print(("written entry   : %7.1f us   (fail > %d)"):format(written_us, FAIL_WRITTEN_US))
print(("100 KB entry    : %7.1f us   (fail > %d)"):format(long_us, FAIL_LONG_US))
print(("Log.setup       : %7.1f us   (fail > %d)"):format(setup_us, FAIL_SETUP_US))
print(("rotation stall  : %7.1f ms   (warn > %d, fail > %d)"):format(worst, WARN_STALL_MS, FAIL_STALL_MS))
if not finished then
	print("rotation did not finish")
end

local pass = finished
	and suppressed_ns <= FAIL_SUPPRESSED_NS
	and written_us <= FAIL_WRITTEN_US
	and long_us <= FAIL_LONG_US
	and setup_us <= FAIL_SETUP_US
	and worst <= FAIL_STALL_MS
print(
	("BENCH name=log suppressed_ns=%.0f written_us=%.1f long_us=%.1f setup_us=%.1f stall_ms=%.1f status=%s"):format(
		suppressed_ns,
		written_us,
		long_us,
		setup_us,
		worst,
		pass and "PASS" or "FAIL"
	)
)
os.exit(pass and 0 or 1)
