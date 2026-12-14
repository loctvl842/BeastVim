#!/usr/bin/env bash
# Runs the specs of test/ in parallel: every *_spec.lua gets its own harness process (own XDG dirs, own
# log file), JOBS at a time, the biggest files first so a long one never starts last.
#
#   scripts/test-parallel.sh [path]        path: a spec file or directory under test/ (default: test)
#   JOBS=4 scripts/test-parallel.sh        processes at once (default: the number of CPUs)
#   TEST_FILTER=tombstones scripts/test-parallel.sh test/libs/finder
#
# Used by `make test-parallel` (which also fetches the harness). Prints one line per file; the output
# of a failing file is printed at the end. Exit status 1 when any file failed.
set -u

cd "$(dirname "$0")/.."
root=$PWD

JOBS=${JOBS:-$(getconf _NPROCESSORS_ONLN)}
NVIM_PRG=${NVIM_PRG:-nvim}
TEST_DEPS=${TEST_DEPS:-.deps/neovim/master}
TEST_FILTER=${TEST_FILTER:-}
target=${1:-test}

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
mkdir -p "$out/logs"

# One file: `$1` is its path. Result line on stdout, full output in logs/<name>.
run_one() {
	spec=$1
	name=$(echo "${spec#test/}" | tr '/' '_')
	log="$out/logs/$name"
	start=$(date +%s)
	# `env -u NVIM_PRG`: the harness reads it to find nvim, and a bare name breaks specs that spawn a child with a
	# changed PATH. Like `make test`, which does not export it.
	NVIM_LOG_FILE="$out/logs/$name.nvim.log" LUA_PATH="$root/$TEST_DEPS/?.lua;;" \
		env -u NVIM_PRG "$NVIM_PRG" --clean -l "$root/$TEST_DEPS/test/runner.lua" -X"$out/xdg/$name" -v \
		--helper="$root/$TEST_DEPS/test/functional/preload.lua" \
		${TEST_FILTER:+--filter="$TEST_FILTER"} "$spec" >"$log" 2>&1
	status=$?
	elapsed=$(($(date +%s) - start))
	if [ $status -eq 0 ]; then
		printf 'ok    %3ds  %s\n' "$elapsed" "$spec"
	else
		printf 'FAIL  %3ds  %s\n' "$elapsed" "$spec"
		echo "$spec" >>"$out/failed"
	fi
}
export -f run_one
export out root NVIM_PRG TEST_DEPS TEST_FILTER

# `ls -S` sorts by size: a rough stand-in for duration.
find "$target" -name '*_spec.lua' -print0 | xargs -0 ls -S | xargs -P "$JOBS" -I{} bash -c 'run_one {}'

if [ -f "$out/failed" ]; then
	echo
	while read -r spec; do
		name=$(echo "${spec#test/}" | tr '/' '_')
		echo "=== $spec"
		sed 's/\x1b\[[0-9;]*m//g' "$out/logs/$name" | grep -av ' OK$' | tail -60
	done < <(sort "$out/failed")
	echo
	echo "FAILED: $(wc -l <"$out/failed" | tr -d ' ') spec file(s)"
	exit 1
fi

passed=$(cat "$out"/logs/* 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | sed -n 's/^PASSED *\([0-9]*\) test.*/\1/p' | awk '{ n += $1 } END { print n + 0 }')
echo
echo "PASSED: ${passed:-0} tests in $(find "$target" -name '*_spec.lua' | wc -l | tr -d ' ') spec files ($JOBS at a time)"
