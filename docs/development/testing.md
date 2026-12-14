# Testing

> See also: [`benchmarking.md`](./benchmarking.md) for perf benches. Tests assert behaviour, benches measure speed.

BeastVim's libs are tested with Neovim's own plugin test harness
([`:help dev-test-plugin`](https://neovim.io/doc/user/dev_test/#dev-test-plugin)).

```sh
make test-parallel                                                    # everything, one process per spec file
make test                                                             # everything under test/, one process
make test TEST_FILE=test/libs/finder/bigram_spec.lua                  # one file
make test TEST_FILE=test/libs/finder/bigram_spec.lua TEST_FILTER=tombstones
rm -rf .deps                                                          # refresh the cached harness
```

`make test-parallel` (`scripts/test-parallel.sh`) runs every `*_spec.lua` in its own harness process, `JOBS` at
a time (default: the number of CPUs), the biggest files first. Each process has its own XDG dirs and log file, so
specs must not share state outside their child Nvim (fixed paths, ports). On a 12-core machine the whole suite takes
about 20 s, serial `make test` about 3 minutes. It prints one line per file and the output of failing files at the
end; `TEST_FILE` (a file or directory) and `TEST_FILTER` work as for `make test`. CI runs this target.

The harness modules are downloaded to `.deps/` from Neovim's `master`. The `Makefile` is vendored
from `contrib/plugin_test.mk` (`NVIM_TEST_VERSION` and `NVIM_PRG` can be overridden).

## Layout

- `test/libs/<lib>/<name>_spec.lua` mirrors `lua/beast/libs/<lib>/`. Only `*_spec.lua` files are run.
- `test/helper.lua` is the shared setup (`h.clear`, `h.n`).
- Fixtures and non-spec helpers live next to the specs that use them, never as `*_spec.lua`.

## Writing a spec

```lua
local t = require("test.testutil")
local h = require("test.helper")
local n = h.n

t.describe("mylib", function()
	t.before_each(h.clear) -- fresh child Nvim, repo on runtimepath, Util/Theme/Git/View published, Log stubbed

	t.it("does the thing", function()
		t.eq(2, n.exec_lua(function()
			return require("beast.libs.mylib").add(1, 1)
		end))
	end)
end)
```

- **Code under test runs in the child Nvim** (`n.exec_lua`); the spec file only drives it and asserts
  with `t.eq`. `exec_lua` functions cannot capture upvalues: pass values as extra arguments.
- **Return plain data.** `nil` comes back as `nil`, but a table cannot hold a `nil` field; return a flag instead.
- **Use the real globals.** `h.clear()` publishes the real `Util`, `Theme`, `Git`, `View`. Stub only what
  reaches outside the process (network, `gh`, `git push`), and do it in the child with a recorder.
- **`Log` is a no-op stub.** `h.clear()` publishes a stub `Log` (every logger method does nothing), because
  libs call `Log.get` at the top of their file and specs must not depend on the real log or write a file.
  Only `test/log/` loads the real one (`test/log/helpers/log.lua`, with a private state dir).
- **Wait with `vim.wait` in the child**, never `sleep` in the spec.
- **Wait for a condition, not for a time.** `vim.wait(ms, cond)` returns as soon as `cond` holds; `ms` is a
  ceiling. Finder specs use `F.settle(ms)`, which waits until `finder.idle()` (no debounce, search, preview
  request or pre-flight pending) and so costs only as long as the picker needs. With no picker open there is
  nothing to watch and it waits the whole `ms`.
- **`vim.fn.writefile` does not `fsync` in specs** (`h.clear` turns the `fsync` option off): fixtures with
  many files would otherwise spend milliseconds per file syncing to disk.
- Test through the public surface so tests survive refactors of the internals.
- UI libs: attach a `Screen` (`require("test.functional.ui.screen")`) and use `screen:expect`.
