window.BENCHMARK_DATA = {
  "lastUpdate": 1798782059585,
  "repoUrl": "https://github.com/loctvl842/BeastVim",
  "entries": {
    "BeastVim Startup": [
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "f048614e9dd8f1c4ed9282868a49f98c63d7378c",
          "message": "ci(bench): publish startup benchmark history to gh-pages\n\nAdds a GitHub Actions workflow that runs scripts/bench-startup.sh on\nevery push to main and on every PR, then uses\nbenchmark-action/github-action-benchmark to:\n\n  * push the hyperfine results into the gh-pages branch under\n    dev/bench/ as a chart dashboard, and\n  * comment on PRs whenever a metric regresses past 115% of the\n    previous best.\n\nscripts/bench-to-benchmark-json.sh is a small jq adapter that turns\nthe hyperfine JSON emitted by bench-startup.sh into the\ncustomSmallerIsBetter format the action expects (mean / stddev /\nmin / max, all in ms).",
          "timestamp": "2026-06-06T10:28:23+07:00",
          "tree_id": "d7d9decd315be2bea6346162b8e672bfe2068069",
          "url": "https://github.com/loctvl842/BeastVim/commit/f048614e9dd8f1c4ed9282868a49f98c63d7378c"
        },
        "date": 1780718332355,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 51.9662523,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 4.498717602576038,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 48.907938,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 70.00314200000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "7e3fdefc294988fb641c181edb4390d39a49e42d",
          "message": "fix(init,key): document built-in keys + cover [/]/<leader> as triggers\n\n- <leader>p (packer UI) had no opts at all — surfaced in hint as the\n  bare key with no description or group. Add desc='Open packer UI'\n  group='Packer'.\n- [B/]B (tabline move buffer) nested their options under a third\n  positional element. Beast.KeymapSpec uses flat options; the packer\n  keys trigger silently dropped mode/desc/group so they showed as\n  'Lazy load X'. Flatten to match the type hint.\n- Default hint triggers only covered <leader>/<localleader>, but\n  beast/init.lua ships [B, ]B, [c, ]c. Add [ and ] to defaults so\n  the hint opens for every prefix Beast itself registers.",
          "timestamp": "2026-06-06T11:16:44+07:00",
          "tree_id": "4a839c48ced164d3a261e2afa44b81dd008713ab",
          "url": "https://github.com/loctvl842/BeastVim/commit/7e3fdefc294988fb641c181edb4390d39a49e42d"
        },
        "date": 1780719446744,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 55.71177810000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 22.067717104228958,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 39.715155,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 116.130673,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "b3b2914228e64281136cd01654f44edf4dd3de02",
          "message": "feat(key/hint): sort by group + opt-in group headers in UI\n\nSort visible children by group label first so rows that share a\ngroup cluster together (Buffer, Git, Packer, ...). Rows with no\ngroup sink to the bottom. Within a group, alphabetical by key.\n\nAdd config.hint.show_group_headers (default false). When enabled,\nrender '── Group ──' separator rows between sections highlighted\nas BeastKeyHintHeader. Ungrouped tail gets a bare '──' separator.\n\nLeverages the explicit group field on every managed keymap — one\nof our advantages over which-key.nvim, where groupings are\ninferred from desc prefixes alone.\n\nbench unchanged: index_p50=237us, open_p50=228us.",
          "timestamp": "2026-06-06T11:32:28+07:00",
          "tree_id": "cb3364e3ea96c2dd778f4d6c6f8a8f4e49f36b99",
          "url": "https://github.com/loctvl842/BeastVim/commit/b3b2914228e64281136cd01654f44edf4dd3de02"
        },
        "date": 1780720427743,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 50.46322485000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.0945597483501028,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 49.117514,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 53.00844800000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "fa86d9d4a2c611bf217b8c9173490d15984b532a",
          "message": "docs(bench): document gh-pages dashboard, drop bogus :Lazy step\n\n* .github/workflows/bench.yml — remove '+Lazy! sync' from the prime\n  step. BeastVim is self-configured (lua/beast/libs/packer on top of\n  vim.pack.add); there is no :Lazy command. First headless start\n  clones missing plugins; second start warms caches.\n* docs/development/bench-ci.md — new reference covering what gets\n  published, when the workflow runs, the one-time setup we already\n  did (orphan gh-pages + 'gh api pages'), tuning knobs, and how to\n  add a baseline config to the same chart.\n* docs/development/benchmarking.md — cross-link to bench-ci.md.\n* README.md — add bench-dashboard badge and a sentence pointing at\n  the per-commit history page.",
          "timestamp": "2026-06-06T11:35:38+07:00",
          "tree_id": "9f9b3457f65ced9dfea3fe66e342cda14c4ca0e9",
          "url": "https://github.com/loctvl842/BeastVim/commit/fa86d9d4a2c611bf217b8c9173490d15984b532a"
        },
        "date": 1780720587230,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 63.205429450000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 40.051825744132834,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 51.387772000000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 232.46572600000002,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "7c87f0821261ff4c253f84e91b078831bd28bf26",
          "message": "fix(git): anchor preview float to source window\n\nTreat preview.width = 'full' as the width of the source window (not the\nwhole editor) and offset the float left by the window's gutter so its\nborder sits flush with the window edge, overriding statuscolumn /\nsigncolumn / numberwidth.",
          "timestamp": "2026-06-06T13:34:47+07:00",
          "tree_id": "b6487004a89b1615b5fecb36aa9d5ec68e3f020f",
          "url": "https://github.com/loctvl842/BeastVim/commit/7c87f0821261ff4c253f84e91b078831bd28bf26"
        },
        "date": 1780727722455,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 52.752183349999996,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.861581970701385,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 50.420759000000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 57.921957000000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "9dea5ee2d8e3bf65523d10e913d9168714971d4a",
          "message": "refactor(key/hint): smooth held-trigger autorepeat + split M.start\n\nFixes the perceived low-fps cursor movement when holding <leader> (or any\nsingle-segment trigger) and simplifies the now-grown M.start function.\n\nBehavior fixes\n--------------\n* On autorepeat detection, feed `trigger .. trigger` instead of a single\n  trigger. The loop consumes two presses (the keymap fire + the one\n  getcharstr eats) so feeding only one halved the visible cursor rate.\n* Replace the fixed 100 ms autorepeat-resume timer with a `vim.on_key`\n  watcher + 50 ms quiet timer. The trigger keymap now stays deleted for\n  the entire hold (zero Lua per OS autorepeat), and re-registers only\n  after input goes quiet — i.e. the user actually released the key.\n\nRefactor (behavior-preserving)\n------------------------------\n* Extract `termcodes`, `feed`, `getchar_to_str` helpers (each previously\n  inlined 5-7 times).\n* Split M.start (130 lines) into named phases, each <30 lines:\n  - try_autorepeat_fast_path\n  - bump_recursion_guard\n  - drain_typeahead_prefix\n  - new_state (also shared by _internal.render_once)\n* M.start is now 56 lines of straight-line orchestration with early\n  returns; reads as a TOC of the lifecycle phases.\n\nVerified: luac syntax check + headless module load.",
          "timestamp": "2026-06-06T19:57:15+07:00",
          "tree_id": "fc437d47dc96c964266be064acb7036aca5ef9a9",
          "url": "https://github.com/loctvl842/BeastVim/commit/9dea5ee2d8e3bf65523d10e913d9168714971d4a"
        },
        "date": 1780750679891,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 50.130241099999985,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.245483763235243,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 48.802875,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 53.323930000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "67ba650ff7af7b06e813cb3ef12e8344a250874c",
          "message": "fix(git): re-apply gutter offset when re-anchoring preview on scroll\n\nWinScrolled handler was hardcoding col = 0, undoing the textoff offset\napplied at open time, so the float jumped rightward past the source\nwindow's statuscolumn/sign/number on the first scroll. Recompute textoff\non each scroll so the float stays flush with the window edge even when\nthe gutter grows mid-preview (e.g. line numbers crossing 99 → 100).",
          "timestamp": "2026-06-07T00:10:08+07:00",
          "tree_id": "2df18e39076aa3a17807f8a8d168d9c6982f19ea",
          "url": "https://github.com/loctvl842/BeastVim/commit/67ba650ff7af7b06e813cb3ef12e8344a250874c"
        },
        "date": 1780765848321,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 25.042563150000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.4393113950062587,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 24.337404,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 25.716779000000002,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "b4066615c67d10a7e6d8c63267d7e41339809f34",
          "message": "feat(bench-ux): add keymaps scenario driving every lua/beast/init.lua binding\n\nNew scenario exercises notification, tabline, window, git hunk\nnav/preview/stage/unstage/reset/repeat, finder pickers, packer UI,\nexplorer toggle, and buffer-delete keymaps end-to-end. Forces\nLOAD_USER_CONFIG=1 + FIXTURE_GIT=1 so git keymaps have real hunks to\noperate on. Brackets each press with :BenchMark km_<name> and prints\nboth aggregate p50/p99 and a per-keymap breakdown via summarise.py\n--per-keymap so cold lazy loads stand out from cheap motions.\n\nsummarise.py gains parse_paint_with_ts + fmt_per_keymap to attribute\neach paint sample to the most recent evt marker while preserving the\nlegacy paint-only parser for existing callers.",
          "timestamp": "2026-06-07T00:15:23+07:00",
          "tree_id": "31a04861c14126dc5ff32d2ffdb79e1639682590",
          "url": "https://github.com/loctvl842/BeastVim/commit/b4066615c67d10a7e6d8c63267d7e41339809f34"
        },
        "date": 1780766160319,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 24.889196700000007,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.8606964113811739,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 24.140849000000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 28.371435,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "c551732009b748dd35a69469a545e3bc6dcbeb4f",
          "message": "Merge branch 'main' of https://github.com/loctvl842/BeastVim",
          "timestamp": "2026-06-08T12:10:08+07:00",
          "tree_id": "127f6e00e94e136628c5325d4236fc2ee581c86c",
          "url": "https://github.com/loctvl842/BeastVim/commit/c551732009b748dd35a69469a545e3bc6dcbeb4f"
        },
        "date": 1780895448831,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 36.400002399999984,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.5620942033137306,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 35.009281,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 39.607155000000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "abb5874cacd5432cd3038e7362283161fae9b004",
          "message": "fix(tabline): invalidate cache on BufFilePost (rename of opened file)\n\nRenaming an opened file from the explorer calls nvim_buf_set_name,\nwhich fires BufFilePre / BufFilePost / BufNew — none of which the\ntabline was listening to. Result: state.dirty stayed false, render()\nreturned the cached string with the old basename, and the cell looked\n\"frozen\" or visually mismatched against the new buffer state.\n\nAdd BufFilePost to the layout-change autocmd list so the cache is\ninvalidated and the next render rebuilds with vim.api.nvim_buf_get_name's\nnew value.\n\nVerified: before rename tabline shows old basename, after\nnvim_buf_set_name + 50ms wait the next render() returns the new\nbasename and the cache string differs.",
          "timestamp": "2026-06-08T19:14:11+07:00",
          "tree_id": "70e671a4fb05c19de613b3cb7ee0560020aa01c3",
          "url": "https://github.com/loctvl842/BeastVim/commit/abb5874cacd5432cd3038e7362283161fae9b004"
        },
        "date": 1780920904434,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 32.4176199,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.5521251975335688,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 30.684275,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 35.995048000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "5d563d96b9b2674e0180edf15a18d4ca8e94579e",
          "message": "feat(git/preview): recompute float width on source window resize\n\nFloat width was computed once when the preview opened and never updated.\nOpening a new split (which halves the source window) left the float\noverflowing its parent.\n\nAdd a WinResized autocmd that:\n  - guards on float + source_win validity\n  - filters via vim.v.event.windows so unrelated splits are ignored\n  - reapplies window config with a freshly computed width and textoff\n\nWidth is recomputed via a closure captured at open-time so the resize\nhandler reuses the same compute_width + body + gutter inputs.",
          "timestamp": "2026-06-09T17:04:44+07:00",
          "tree_id": "d750c6c5b2a1de25c1b195f76725cfeb602f4656",
          "url": "https://github.com/loctvl842/BeastVim/commit/5d563d96b9b2674e0180edf15a18d4ca8e94579e"
        },
        "date": 1780999539007,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 34.38565559999999,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 2.3010909349642104,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 32.729393,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 41.547977,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "3f2feb01da1d69cff4c35c61d63df72fb0ea2832",
          "message": "dev: easier developing nvim config",
          "timestamp": "2026-06-09T17:54:37+07:00",
          "tree_id": "56879a2eea5d9972a235cba90cb1f66705b798ba",
          "url": "https://github.com/loctvl842/BeastVim/commit/3f2feb01da1d69cff4c35c61d63df72fb0ea2832"
        },
        "date": 1781002524000,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 36.60585595,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 2.56141246949726,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 34.142991,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 43.503213,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "0734312430949b21a54a68d8ff6dead4f4ae1948",
          "message": "refactor: lazy load all libs",
          "timestamp": "2026-06-10T18:06:05+07:00",
          "tree_id": "0d50153364c828a9df3d805dc8aef0f32379612e",
          "url": "https://github.com/loctvl842/BeastVim/commit/0734312430949b21a54a68d8ff6dead4f4ae1948"
        },
        "date": 1781089602906,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 24.056152,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 12.308320488415758,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 19.395823,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 70.97093800000002,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "c4e3f7e969d77cee64954403ee5a4666a96b0178",
          "message": "fix(blink): early load for CmdlineEnter",
          "timestamp": "2026-06-10T19:35:18+07:00",
          "tree_id": "e34fdd83f87d3144cb39c5c4c9908254b3054823",
          "url": "https://github.com/loctvl842/BeastVim/commit/c4e3f7e969d77cee64954403ee5a4666a96b0178"
        },
        "date": 1781094957579,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 24.78069925,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.6044218182005255,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 24.017533,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 26.333374000000003,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "1be112475c903327070ba5f029ce69b8025a3124",
          "message": "docs(codemap): refresh lsp section after attach/keys/diagnostics inline",
          "timestamp": "2026-06-15T22:41:39+07:00",
          "tree_id": "94cb3f3b2a15e92cc2357d8770eb4cf93cef7513",
          "url": "https://github.com/loctvl842/BeastVim/commit/1be112475c903327070ba5f029ce69b8025a3124"
        },
        "date": 1781538150012,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 26.58694535,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.38847900044407635,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 25.833066000000002,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 27.458816,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "ebbc265020a9c849195202a99b96f74eeac497e8",
          "message": "chore(treesitter): better enable context by default",
          "timestamp": "2026-06-16T16:38:26+07:00",
          "tree_id": "d358e9ffc27b39ea62d5e7616af35022bd436054",
          "url": "https://github.com/loctvl842/BeastVim/commit/ebbc265020a9c849195202a99b96f74eeac497e8"
        },
        "date": 1781602841790,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 22.018713750000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.7743413985928453,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 21.322126,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 24.055537,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "b3b997679f96243e00e6f739d3ec1ff193915e4f",
          "message": "style: better highlighting",
          "timestamp": "2026-06-16T16:47:21+07:00",
          "tree_id": "317f3b4ad8cfa1dc4340616736395da6308f7dc9",
          "url": "https://github.com/loctvl842/BeastVim/commit/b3b997679f96243e00e6f739d3ec1ff193915e4f"
        },
        "date": 1781603283646,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 26.326136700000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.33828099249169796,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 25.863591000000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 27.325497000000002,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "b18a75701ec51aa366240d0158b754addff588ea",
          "message": "feat(finder): highlight the matched text in grep/LSP list rows\n\nGrep and LSP match lines showed the line content unhighlighted, so it\nwasn't obvious what matched. Split the matched substring into its own\nBeastFinderListMatch segment in the live_grep formatter (rendered by the\nexisting list highlight path). The range comes from match_text for grep\nand from end_pos for LSP, with a plain-text fallback search when the\nreported column doesn't line up (e.g. ugrep visual vs byte columns).",
          "timestamp": "2026-06-27T20:14:49+07:00",
          "tree_id": "b844f8f4ebd2fb986f33ffd6e05dc5d3386b8b22",
          "url": "https://github.com/loctvl842/BeastVim/commit/b18a75701ec51aa366240d0158b754addff588ea"
        },
        "date": 1782568860811,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 36.76286475,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 32.84309416294307,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 22.712052,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 135.811913,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "90d7c09963ca8971d2f4c74bed96a56e5522eed1",
          "message": "feat(finder): bigram prefilter stats ring + debug subcommands\n\nRecord per-query prefilter/total ms, survivor count, hits (opt-in via\n:BeastFinderBigramDebug enable). enable/disable/stats subcommands. Includes\nrg-first ordering in ensure_cmd. Zero cost when stats disabled.",
          "timestamp": "2026-06-29T15:13:13+07:00",
          "tree_id": "51074b9f46b81009cbcd7228397540e66356fa98",
          "url": "https://github.com/loctvl842/BeastVim/commit/90d7c09963ca8971d2f4c74bed96a56e5522eed1"
        },
        "date": 1782734599559,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 35.22510530000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 2.4500676018523313,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 33.894183,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 44.084596000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "714d3479eb6ca677ecfe652426437cd992f3ea05",
          "message": "chore(finder): better default engine",
          "timestamp": "2026-06-30T23:04:42+07:00",
          "tree_id": "51f0adfe562db861b0efbefc43f03a2cfb0d8ead",
          "url": "https://github.com/loctvl842/BeastVim/commit/714d3479eb6ca677ecfe652426437cd992f3ea05"
        },
        "date": 1782835522176,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 39.47265550000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 9.691912299473886,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 35.642242,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 79.447345,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "dec476382b4ef8614afecda8314e5f7461d57c0f",
          "message": "refactor(finder): colocate engine under source/live_grep/\n\nThe bigram engine is only used by live_grep, so nest it with its consumer:\n- source/live_grep.lua        -> source/live_grep/init.lua\n- finder/engine/*             -> source/live_grep/engine/*\nAll require paths updated (beast.libs.finder.engine.* ->\nbeast.libs.finder.source.live_grep.engine.*), incl. tests, bench-grep, and the\nbuilder subprocess entry. index.lua's self-locate depth bumped 5->7 `:h` for the\ndeeper path (LUA_ROOT still resolves to lua/, builder script still found).\n\nThe moved init.lua also carries prior in-progress live_grep polish (parse_mode\ndefault \"rg\", annotated spawn_opts table) that came along with the file — both\nbehaviorally inert.\n\nVerified: 39/39 tests (subprocess build exercises the new LUA_ROOT), bench PASS,\nstylua clean, live_grep source require-loads.",
          "timestamp": "2026-07-01T11:06:08+07:00",
          "tree_id": "c687df0235434c2d5cdd3d6c29a811e83ba55ec7",
          "url": "https://github.com/loctvl842/BeastVim/commit/dec476382b4ef8614afecda8314e5f7461d57c0f"
        },
        "date": 1782879658369,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 43.680603250000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 29.69764251950029,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 34.07110300000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 166.82100400000002,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "07b79a381e70eb3aa0aba5914f48e958eda74bae",
          "message": "chore(scripts): add bench-grep-ab and make-finder-bench-repo scripts",
          "timestamp": "2026-07-16T01:04:49+07:00",
          "tree_id": "3204d8bdb7cafd06fa6c09c12e77de00d382b120",
          "url": "https://github.com/loctvl842/BeastVim/commit/07b79a381e70eb3aa0aba5914f48e958eda74bae"
        },
        "date": 1784138735608,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 38.3971414,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.971943318598386,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 37.051068,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 41.298087,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "20e52dee9f70e5427d204f5b9dbc489b1c08d784",
          "message": "docs: some preview images",
          "timestamp": "2026-07-17T14:37:26+07:00",
          "tree_id": "c37f4050d1a189bc1f405d782779713a844f6e3f",
          "url": "https://github.com/loctvl842/BeastVim/commit/20e52dee9f70e5427d204f5b9dbc489b1c08d784"
        },
        "date": 1784273885829,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 38.65465485000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.49259335784272024,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 37.794225,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 39.393631000000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "96c414a5338fa411918d7668a4e27a049f0bc848",
          "message": "docs(dev-specs): add frontmatter",
          "timestamp": "2026-07-17T14:40:06+07:00",
          "tree_id": "942a7a9d76c08b0ec6f5b05b8b1a39b667168009",
          "url": "https://github.com/loctvl842/BeastVim/commit/96c414a5338fa411918d7668a4e27a049f0bc848"
        },
        "date": 1784274038449,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 36.9523687,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.6000889270847248,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 36.209101000000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 38.461482000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "fe55e8e56ba5d9fc9115532e9064ff7d1b108fb8",
          "message": "docs: backfill BeastVim PM specs",
          "timestamp": "2026-07-17T15:53:30+07:00",
          "tree_id": "789c10ed18e939aa6ea761494e8b2ab12d31e45c",
          "url": "https://github.com/loctvl842/BeastVim/commit/fe55e8e56ba5d9fc9115532e9064ff7d1b108fb8"
        },
        "date": 1784278448772,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 38.69456745,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.215826596496889,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 36.84922,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 41.027308000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "89bc93990532bb128981ac480fcdf085681c843e",
          "message": "fix(explorer): focus wrong win on splitting same buffer",
          "timestamp": "2026-07-20T09:28:40+07:00",
          "tree_id": "714f603d153c9c11d01645a9a1b4e4902bf165fc",
          "url": "https://github.com/loctvl842/BeastVim/commit/89bc93990532bb128981ac480fcdf085681c843e"
        },
        "date": 1784517495187,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 39.4388821,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.5727423659889511,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 38.24676,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 40.506691000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "d16d9ca9ff5b26603a8a1159e129438cffed499c",
          "message": "test(key): gf should not interrupt",
          "timestamp": "2026-07-20T19:36:43+07:00",
          "tree_id": "ec648287fd6efcd823fd6ea321fa7ce99faabf52",
          "url": "https://github.com/loctvl842/BeastVim/commit/d16d9ca9ff5b26603a8a1159e129438cffed499c"
        },
        "date": 1784551056460,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 36.71797255,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.46592261222613923,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 35.911121,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 37.561248000000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "0670a1ac0c63647a5b0fa8cb9bc2e1b4fb4838d5",
          "message": "docs(session): regenerate codemap, mark session-init dev spec complete\n\nAdds the session lib to docs/CODEMAP/{architecture,libraries,INDEX}.md\nand checks off the dev spec's success criteria.",
          "timestamp": "2026-07-21T00:44:14+07:00",
          "tree_id": "eaa9a0e0150dcfaeb004c1225d5fde2afdd48a6b",
          "url": "https://github.com/loctvl842/BeastVim/commit/0670a1ac0c63647a5b0fa8cb9bc2e1b4fb4838d5"
        },
        "date": 1784702810655,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 37.45214725,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.6779877168598487,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 36.445916000000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 39.539657000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "8bc70c79d407e0aced59ff25950740e9f002cd49",
          "message": "refactor(session): no-need for session loading folds",
          "timestamp": "2026-07-26T14:35:58+07:00",
          "tree_id": "e5231efd25deecbb8a346ed66d1d2568bd44e7c2",
          "url": "https://github.com/loctvl842/BeastVim/commit/8bc70c79d407e0aced59ff25950740e9f002cd49"
        },
        "date": 1785051390978,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 36.01115635,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.5663167108373267,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 35.410724,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 37.970789,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "06ce7d751104ad27bc49eb0ca51d3348c0b04ea0",
          "message": "feat(starter): allow remap actions",
          "timestamp": "2026-07-22T20:43:09+07:00",
          "tree_id": "9bf75d171362f79e6472403ebe9bfc8ac9d415fa",
          "url": "https://github.com/loctvl842/BeastVim/commit/06ce7d751104ad27bc49eb0ca51d3348c0b04ea0"
        },
        "date": 1785051393333,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 35.85662380000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.47904635165532095,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 35.160162,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 36.861326,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "51d0bb5dcf561cba51e6f63bd6d6c987a012324b",
          "message": "feat(session): km to load last session",
          "timestamp": "2026-07-26T14:39:36+07:00",
          "tree_id": "422f1fb18c9ddf6ccb596bf9df497d8c4556f20e",
          "url": "https://github.com/loctvl842/BeastVim/commit/51d0bb5dcf561cba51e6f63bd6d6c987a012324b"
        },
        "date": 1785051611147,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 35.4566501,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.328209436297345,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 34.925626,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 36.28295,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "768d865c5fcea259be5e4813f6a68fb877e89638",
          "message": "chore: symlink to .claude",
          "timestamp": "2026-07-26T16:48:56+07:00",
          "tree_id": "c7c2b2fa0c96f57205142df8fd9118c1e2ad0820",
          "url": "https://github.com/loctvl842/BeastVim/commit/768d865c5fcea259be5e4813f6a68fb877e89638"
        },
        "date": 1785059373132,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 42.38651550000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.6088276271879559,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 41.655042,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 43.667042,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "9449499dfda0667b7401be5164ef169638aa4315",
          "message": "breadcrumb: invalidate on BufFilePost so rename rewire updates winbar",
          "timestamp": "2026-07-26T16:56:55+07:00",
          "tree_id": "d2ed38c6f0bff80e023c70f1232ffb2b1ba561be",
          "url": "https://github.com/loctvl842/BeastVim/commit/9449499dfda0667b7401be5164ef169638aa4315"
        },
        "date": 1785246365089,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 40.02037665,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.3390395616853857,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 39.42548300000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 40.80261,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "9f648e5a0d5f4bdbe911fffd8365b645494c1313",
          "message": "docs: pm/dev specs and codemap for session-explorer-state\n\nAdds the PM spec and dev spec for the explorer session-restore\nfeature, and refreshes the CODEMAP to reflect explorer.open()'s new\nopts.restore flag, its module trigger, and session's explorer-state\nsidecar.",
          "timestamp": "2026-07-28T22:25:12+07:00",
          "tree_id": "f011216a443aee827ee4edf660d8aad8d8cd3088",
          "url": "https://github.com/loctvl842/BeastVim/commit/9f648e5a0d5f4bdbe911fffd8365b645494c1313"
        },
        "date": 1785329750133,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 41.36289135,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.6761051400723409,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 40.32889,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 42.823037,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "87b57d9a7bfcfcc24fa770d879cfe48950396722",
          "message": "fix(explorer): fix opts.restore regression, get buffer name before ensure_explorer\n\n0e777b7 moved ensure_explorer(dir) ahead of reading the current buffer\nname. On a first open, ensure_explorer creates the split via\nui.create(), which runs vsplit and makes the new explorer window\ncurrent — so nvim_buf_get_name(0) read afterward returned the\nexplorer's own empty buffer instead of the file being edited,\nsilently breaking auto-focus-on-current-file.",
          "timestamp": "2026-07-29T20:10:44+07:00",
          "tree_id": "cdcfbf0c77fc23a1ceb72a380496923ecf1fae0f",
          "url": "https://github.com/loctvl842/BeastVim/commit/87b57d9a7bfcfcc24fa770d879cfe48950396722"
        },
        "date": 1785330813053,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 41.52463175,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.7469642726643184,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 40.407075,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 42.711443,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "69f4868b437e9b889b02188b65cfd7004fe35bb3",
          "message": "docs(visibility): update codemaps and mark dev spec complete\n\nRegenerates docs/CODEMAP/ to reflect the new beast.visibility module and its\nconsumers (explorer, finder, tabline), and closes out\ndocs/dev-specs/visibility-init.md with the Completed section: commit list,\ndeviations from plan, and verification results.",
          "timestamp": "2026-07-29T23:44:49+07:00",
          "tree_id": "ec0967a454b7178b6a78bd7f9085c15462e523de",
          "url": "https://github.com/loctvl842/BeastVim/commit/69f4868b437e9b889b02188b65cfd7004fe35bb3"
        },
        "date": 1785420684023,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 41.9388778,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.4167077852402721,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 41.38239000000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 43.094055000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "e0778168348fa996e11cffb4826ee34b4aa9138f",
          "message": "docs(visibility-init): add commit",
          "timestamp": "2026-07-30T22:12:12+07:00",
          "tree_id": "6a5d1ee75c7d9190e21bc81a3c2b642f77ae6f38",
          "url": "https://github.com/loctvl842/BeastVim/commit/e0778168348fa996e11cffb4826ee34b4aa9138f"
        },
        "date": 1785424370925,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 40.835996249999994,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.0388589715342238,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 39.320683,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 43.132876,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "1e7b717dfef6e915f1fd8e9d76be1e5e83c301d6",
          "message": "chore: remove fff.nvim",
          "timestamp": "2026-07-31T21:59:25+07:00",
          "tree_id": "b0d8b80deb972b38521211ae7d7770a69b2b8b2b",
          "url": "https://github.com/loctvl842/BeastVim/commit/1e7b717dfef6e915f1fd8e9d76be1e5e83c301d6"
        },
        "date": 1785510007419,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 41.4720325,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.40113862272713324,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 40.825409,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 42.345879000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "60852a49acc8d0c69ff37ddbddc13a33cd43dbbd",
          "message": "feat(formatting): add conform.nvim",
          "timestamp": "2026-08-05T23:50:04+07:00",
          "tree_id": "f926ddcd1b8cf43270ab6048ac42a870453507a2",
          "url": "https://github.com/loctvl842/BeastVim/commit/60852a49acc8d0c69ff37ddbddc13a33cd43dbbd"
        },
        "date": 1785948656897,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 340.2487683500001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 45.087486603169864,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 303.66695300000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 469.55381,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "82691072bca1f96807890a32d1a3e1b568cee529",
          "message": "feat: support python",
          "timestamp": "2026-08-06T00:08:20+07:00",
          "tree_id": "0a87d0c08510df50180a88290a482559e84c5737",
          "url": "https://github.com/loctvl842/BeastVim/commit/82691072bca1f96807890a32d1a3e1b568cee529"
        },
        "date": 1785949739863,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 31.574486599999993,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.37825213318053014,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 31.084283,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 32.599731,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "3ba0ac777d5230d473fe290482470920a356982d",
          "message": "Merge pull request #1 from loctvl842/feat/osc52-clipboard-ssh\n\nFeat/osc52 clipboard ssh",
          "timestamp": "2026-08-06T10:15:17+07:00",
          "tree_id": "ed187414234a5d43d7548b3122a707ba15257a15",
          "url": "https://github.com/loctvl842/BeastVim/commit/3ba0ac777d5230d473fe290482470920a356982d"
        },
        "date": 1785986156059,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 45.97983334999999,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 43.161718759428446,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 24.828247,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 174.988885,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "c629d2bde779348afd4ae26c9b5e6182d85afdec",
          "message": "Merge branch 'main' of https://github.com/loctvl842/BeastVim",
          "timestamp": "2026-08-08T10:49:09+07:00",
          "tree_id": "7d5c11644a8a86376f9dc8e3a68e8dd7e2ec7852",
          "url": "https://github.com/loctvl842/BeastVim/commit/c629d2bde779348afd4ae26c9b5e6182d85afdec"
        },
        "date": 1786160993522,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 41.90490575,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.9027057949185696,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 40.296789,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 43.426571,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "c30504d67cfdb494c472a080e6b5999bf829456e",
          "message": "chore(finder): termopen (deprecated) -> job_start + term=true",
          "timestamp": "2026-08-08T11:03:10+07:00",
          "tree_id": "34d2b8580c264d44abf2127510563aedaa693f3b",
          "url": "https://github.com/loctvl842/BeastVim/commit/c30504d67cfdb494c472a080e6b5999bf829456e"
        },
        "date": 1786161821804,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 38.975843200000014,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.6985201573097493,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 37.698228,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 45.522237,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "9c83341e60e1b1ee5167c5dc0d814e754c9f0831",
          "message": "fix(finder): action.open_file use 1-indexed based",
          "timestamp": "2026-08-08T11:31:38+07:00",
          "tree_id": "3ea45a3aeb636d926177351788b456704247fe43",
          "url": "https://github.com/loctvl842/BeastVim/commit/9c83341e60e1b1ee5167c5dc0d814e754c9f0831"
        },
        "date": 1786163543299,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 116.40944075,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 85.39039729573015,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 31.762148000000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 295.338023,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "ef31ad3ef9720211d5b004eea3eb8f34c06b5be6",
          "message": "fix(finder): guard singleton instance from reentrant open() in reset()\n\nreset() unconditionally nils the module-level `instance` singleton at\nthe end, even if a reentrant open() (e.g. triggered from an on_close\ncallback) already installed a newer instance during cleanup. That nil\nwould let a later open() skip closing the still-visible finder,\nallowing two to stack. Only clear it if it's still self's own.",
          "timestamp": "2026-08-08T11:32:01+07:00",
          "tree_id": "43118191ab19db86b8cececa449245406b6b2982",
          "url": "https://github.com/loctvl842/BeastVim/commit/ef31ad3ef9720211d5b004eea3eb8f34c06b5be6"
        },
        "date": 1786163553582,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 38.369844549999996,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.46375250843804255,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 37.535365,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 39.618369,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "3d80c2113b7feffc84d469a3e0365538db3ee6f7",
          "message": "Merge pull request #2 from loctvl842/feat/lsp-document-highlight\n\nfeat(lsp): support textDocument/documentHighlight",
          "timestamp": "2026-08-08T17:29:43+07:00",
          "tree_id": "32dcf10cc87d913d865336fd8a56d7bd3283f343",
          "url": "https://github.com/loctvl842/BeastVim/commit/3d80c2113b7feffc84d469a3e0365538db3ee6f7"
        },
        "date": 1786185015937,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 25.724290399999997,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.5817097631375255,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 25.050121,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 27.426284000000003,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "99d17ff0989ae69155a93ce619c94fa4724c0003",
          "message": "Merge branch 'main' of https://github.com/loctvl842/BeastVim",
          "timestamp": "2026-08-09T00:48:54+07:00",
          "tree_id": "3bf3514730c3673be4bdd0870742b9b40ce7664e",
          "url": "https://github.com/loctvl842/BeastVim/commit/99d17ff0989ae69155a93ce619c94fa4724c0003"
        },
        "date": 1786211367974,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 40.084186700000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.5399523322436707,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 39.016090000000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 40.915890000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loctranphuc.le@worldquant.com",
            "name": "locle"
          },
          "committer": {
            "email": "loctranphuc.le@worldquant.com",
            "name": "locle"
          },
          "distinct": true,
          "id": "7558dae988bc34d84ff4df240eec6fb56a26f418",
          "message": "fix(explorer): some dir cannot recognize type",
          "timestamp": "2026-08-12T02:10:21-04:00",
          "tree_id": "cdfdb9ca3f96e693c65e50d65e96a0df91b01a79",
          "url": "https://github.com/loctvl842/BeastVim/commit/7558dae988bc34d84ff4df240eec6fb56a26f418"
        },
        "date": 1786515065387,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 40.14431545000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.7701441765722542,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 38.689115,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 41.433911,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "a1bb4381cd60b72ad04ff56a2d24c282c19e4acb",
          "message": "Merge branch 'main' of https://github.com/loctvl842/BeastVim",
          "timestamp": "2026-08-24T09:30:38+07:00",
          "tree_id": "9369b3a3aacea0dcebb9a3a040c3544fc79c28ba",
          "url": "https://github.com/loctvl842/BeastVim/commit/a1bb4381cd60b72ad04ff56a2d24c282c19e4acb"
        },
        "date": 1787538695912,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 366.06190835,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 6.303370788534419,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 357.71104,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 381.19581300000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "e007367c3be3d74c3362118037f4907fd1ffcf4a",
          "message": "fix(explorer): wrong filetype detected at root",
          "timestamp": "2026-08-31T14:47:21+07:00",
          "tree_id": "ac52536d4ec830420905910e6688bfe61c3ef741",
          "url": "https://github.com/loctvl842/BeastVim/commit/e007367c3be3d74c3362118037f4907fd1ffcf4a"
        },
        "date": 1788162481674,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 245.00331419999995,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 7.591513748357105,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 236.12664300000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 263.02546600000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "714c18e7b124c35daeec3b4aaabe4eadeb6ffcf1",
          "message": "refactor(finder): early clear image finder",
          "timestamp": "2026-08-31T14:53:08+07:00",
          "tree_id": "b1e3c183b45dc72c80b807ca0cdc38dade6bcde9",
          "url": "https://github.com/loctvl842/BeastVim/commit/714c18e7b124c35daeec3b4aaabe4eadeb6ffcf1"
        },
        "date": 1788162829608,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 256.39830930000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 49.754854076117,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 234.652936,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 464.81403400000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "00aba1e7bbcd69c250d7ac9466b27f49d8e8b161",
          "message": "feat(explorer): paste should refresh git",
          "timestamp": "2026-09-05T00:10:10+07:00",
          "tree_id": "1a357e42969500050e0b8f6e71fea1962c613481",
          "url": "https://github.com/loctvl842/BeastVim/commit/00aba1e7bbcd69c250d7ac9466b27f49d8e8b161"
        },
        "date": 1788541851335,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 215.0717093,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 5.792470815366465,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 203.94620600000002,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 228.719028,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "60901e93eabda3ada01902ced2e49f0a1383397b",
          "message": "update typescript",
          "timestamp": "2026-09-07T20:52:39+07:00",
          "tree_id": "9060be4282d76314e01bc6bc2395c8bd93f38fd0",
          "url": "https://github.com/loctvl842/BeastVim/commit/60901e93eabda3ada01902ced2e49f0a1383397b"
        },
        "date": 1788789204781,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 315.60203015,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 12.352200301237337,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 301.300238,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 344.001067,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "b81793be02e537a0d8a7d9af907c1caad858bf7d",
          "message": "fix(clipboard): osc broken cannot paste internallyu",
          "timestamp": "2026-09-07T21:21:03+07:00",
          "tree_id": "85f9e89abf4be99e82a6aecfc897d165eacf2f70",
          "url": "https://github.com/loctvl842/BeastVim/commit/b81793be02e537a0d8a7d9af907c1caad858bf7d"
        },
        "date": 1788790905768,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 289.76896845000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 12.253676028202896,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 275.216446,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 306.381947,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "329c03fc1bc2c096814d5149e6f116919fe390bb",
          "message": "refactor(theme): split palette extraction into per-kind sources",
          "timestamp": "2026-10-07T21:16:55+07:00",
          "tree_id": "db9a7c6d4e27e086ad64e53e1adc580a6f738a5d",
          "url": "https://github.com/loctvl842/BeastVim/commit/329c03fc1bc2c096814d5149e6f116919fe390bb"
        },
        "date": 1791382660641,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 228.10286545,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 5.555952690845181,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 220.32134900000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 240.65498300000002,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "392ab08a226b115f6ef8d484d21b48c902ee9f43",
          "message": "style: better match monokai",
          "timestamp": "2026-10-07T23:42:57+07:00",
          "tree_id": "1741d848b4ca359e92f03d6bd1d77452fb3431bc",
          "url": "https://github.com/loctvl842/BeastVim/commit/392ab08a226b115f6ef8d484d21b48c902ee9f43"
        },
        "date": 1791391429319,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 407.01537190000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 61.869057573881086,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 371.877023,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 598.372598,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "19db39c59dea2e15edceccbe7b7f4d9f242caf56",
          "message": "feat(finder): group colorschemes as beastvim, builtin, plugin",
          "timestamp": "2026-10-08T00:04:22+07:00",
          "tree_id": "51bafa29facad58676bd9c9878e78ce7f3d70e9d",
          "url": "https://github.com/loctvl842/BeastVim/commit/19db39c59dea2e15edceccbe7b7f4d9f242caf56"
        },
        "date": 1791392721108,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 368.5190232500001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 76.20147168487964,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 336.03067000000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 633.085263,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "f1ee019caa6ebc6dbddde52c8cb97a0e762ca0be",
          "message": "style(theme): distinct NormalFloat and FloatBorder",
          "timestamp": "2026-10-08T00:11:28+07:00",
          "tree_id": "eb7accc6fa521f06f19d2d56fed1993080b8e2e4",
          "url": "https://github.com/loctvl842/BeastVim/commit/f1ee019caa6ebc6dbddde52c8cb97a0e762ca0be"
        },
        "date": 1791393137591,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 354.12792390000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 75.70228819751274,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 302.32408,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 593.6067,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "a1bd9d740ce9d93928cfda59b89d87882d0b506b",
          "message": "feat(statusline): add blink source status component",
          "timestamp": "2026-10-08T21:50:52+07:00",
          "tree_id": "c3b9c0a6c27f00f81c45663be0627811780fff72",
          "url": "https://github.com/loctvl842/BeastVim/commit/a1bd9d740ce9d93928cfda59b89d87882d0b506b"
        },
        "date": 1791471669922,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 392.41046335,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 56.630269140160216,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 338.485401,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 578.2070110000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "67ce5a1aebb53a9f71a8ecf764d6fcf3e25f191c",
          "message": "fix(treesitter): restart highlighter after :e re-fires FileType",
          "timestamp": "2026-10-10T13:47:00+07:00",
          "tree_id": "4cca935b1e6231454603eb0a2bbcb8ffa8937701",
          "url": "https://github.com/loctvl842/BeastVim/commit/67ce5a1aebb53a9f71a8ecf764d6fcf3e25f191c"
        },
        "date": 1791614900452,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 399.9099019,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 59.37756094203236,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 346.11156400000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 524.6478079999999,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "d617aa86abcb0a52f857e8c2c800239b65736612",
          "message": "fix(finder): no re-edit in current file",
          "timestamp": "2026-10-12T21:42:08+07:00",
          "tree_id": "0b78e28675665d49c966b44d3d9a2034012db237",
          "url": "https://github.com/loctvl842/BeastVim/commit/d617aa86abcb0a52f857e8c2c800239b65736612"
        },
        "date": 1791816181129,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 318.0578616500001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 11.38760295669951,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 300.89683,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 345.61133900000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "a6f27e3c6978a0b3e3db663c0cd8d806f0ee554c",
          "message": "fix(finder): wrong jump when go-to-definition",
          "timestamp": "2026-10-22T23:57:36+07:00",
          "tree_id": "f7b0faad3482c4648dd21bed22aed95200afd834",
          "url": "https://github.com/loctvl842/BeastVim/commit/a6f27e3c6978a0b3e3db663c0cd8d806f0ee554c"
        },
        "date": 1792688320151,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 361.55055964999997,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 9.404948852055714,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 346.16345200000006,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 380.40850200000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "2fbf4a8677476f4c37c5316b583026245dd8028b",
          "message": "style: apply red/yellow/green to git hl",
          "timestamp": "2026-10-24T15:56:29+07:00",
          "tree_id": "a74550ecbc3b1e2a42c8c5e0ee0abb3adc2ae17b",
          "url": "https://github.com/loctvl842/BeastVim/commit/2fbf4a8677476f4c37c5316b583026245dd8028b"
        },
        "date": 1792832256251,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 383.28013225000007,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 71.28100509913233,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 333.57313700000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 541.810028,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "01e8ecef10ed0aad465cc3fd05b9114f3298bd12",
          "message": "docs(toast): add repeat-count specs, mockup, codemap and manual harness series",
          "timestamp": "2026-10-27T00:37:31+07:00",
          "tree_id": "76e49a24967355895139e40b7bcf03963c2b9268",
          "url": "https://github.com/loctvl842/BeastVim/commit/01e8ecef10ed0aad465cc3fd05b9114f3298bd12"
        },
        "date": 1793036375802,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 365.0647274500001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 43.00109826650667,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 333.39311200000003,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 476.60669000000007,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "d9dd651a0f0fa393c6d0be16c7ff930087532bca",
          "message": "style: a little lighter for neovim current line",
          "timestamp": "2026-11-05T21:56:00+07:00",
          "tree_id": "d51c12508f2c9ac9f5ce26bdb2b9ce4a75a8f8f1",
          "url": "https://github.com/loctvl842/BeastVim/commit/d9dd651a0f0fa393c6d0be16c7ff930087532bca"
        },
        "date": 1793890605754,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 346.35470324999994,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 16.24736703584868,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 335.71740500000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 411.021585,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "c2c7ee0783d0f9273bd4c00d143bbcbda340bfc8",
          "message": "chore: update markdown to remote path",
          "timestamp": "2026-11-05T21:56:50+07:00",
          "tree_id": "d65a9c59755b9cfe7e1cfae6367a9d698dc557ca",
          "url": "https://github.com/loctvl842/BeastVim/commit/c2c7ee0783d0f9273bd4c00d143bbcbda340bfc8"
        },
        "date": 1793890666011,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 306.16287480000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 8.682211802380326,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 297.018455,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 327.47448900000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "82dee150bbde3983c4410e0057c20599ac1abe1c",
          "message": "fix(lang): install markdown plugin from its github url",
          "timestamp": "2026-11-05T22:06:29+07:00",
          "tree_id": "e38890d084d904df894e81568a6c80583fcd6955",
          "url": "https://github.com/loctvl842/BeastVim/commit/82dee150bbde3983c4410e0057c20599ac1abe1c"
        },
        "date": 1793943498837,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 298.1810762,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 10.632952490348126,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 285.188147,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 321.020264,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "336bbe4e304b4e103cb6defcebacdf96cf31cdd2",
          "message": "feat(tabline): add optional PID badge",
          "timestamp": "2026-11-07T07:57:06+07:00",
          "tree_id": "911972bfdd51f72e8eeb8ac6323d8fdccf2689f5",
          "url": "https://github.com/loctvl842/BeastVim/commit/336bbe4e304b4e103cb6defcebacdf96cf31cdd2"
        },
        "date": 1794013113242,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 339.56850195,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 67.99121344802164,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 297.085985,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 582.4184700000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "6e43b0634dc89cfe1708fe9b1cdccfbd2bacaa73",
          "message": "fix(session): skip closing explorer when it is the last window\n\nClosing the last window raised E444 in VimLeavePre, which left a\nhit-enter prompt when quitting a file with the explorer open.",
          "timestamp": "2026-11-08T20:01:32+07:00",
          "tree_id": "14e92c43c45f6c0fa958b07901a3ea3d913bf407",
          "url": "https://github.com/loctvl842/BeastVim/commit/6e43b0634dc89cfe1708fe9b1cdccfbd2bacaa73"
        },
        "date": 1794188692680,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 332.12951699999996,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 7.6669533558859255,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 319.80478,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 349.70205100000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "7cbfd137f62837e5bc22d9041bac22666a507447",
          "message": "ci(bench): install hyperfine from its github release instead of apt",
          "timestamp": "2026-11-11T21:57:27+07:00",
          "tree_id": "b43f27456b6305a6b0374f812c50574653a5e310",
          "url": "https://github.com/loctvl842/BeastVim/commit/7cbfd137f62837e5bc22d9041bac22666a507447"
        },
        "date": 1794409071911,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 40.80684515000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 3.0442182418703556,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 39.127884,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 53.221953,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "aaac1731ba73bfa6aa22db52e5ce86a955cc98d1",
          "message": "docs(finder): note the thick selection block in the swatches spec",
          "timestamp": "2026-11-12T00:55:01+07:00",
          "tree_id": "4ebae9178088a64b519f6da7213cf38fa5102ea9",
          "url": "https://github.com/loctvl842/BeastVim/commit/aaac1731ba73bfa6aa22db52e5ce86a955cc98d1"
        },
        "date": 1794419911678,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 37.43088914999999,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.5460314318549874,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 36.776857,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 38.792007000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "b719d39944083cd4a9474b7eed7c6d50ad346b33",
          "message": "fix(finder): open the colorscheme picker on the current theme and skip no-op restores",
          "timestamp": "2026-11-12T01:36:17+07:00",
          "tree_id": "8444fbb58fbb89f98aaf6d15a3570c8fb1ceb7f3",
          "url": "https://github.com/loctvl842/BeastVim/commit/b719d39944083cd4a9474b7eed7c6d50ad346b33"
        },
        "date": 1794422220058,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 37.62493955,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 7.267935817370847,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 33.161217,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 62.837193,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "a1b8ee2304ca87314be467378c8f27254b98a544",
          "message": "docs(git): spec and codemap for preview word diff",
          "timestamp": "2026-11-14T09:30:31+07:00",
          "tree_id": "021d1b78be03509aaa27212dd02b10621f5e2f34",
          "url": "https://github.com/loctvl842/BeastVim/commit/a1b8ee2304ca87314be467378c8f27254b98a544"
        },
        "date": 1794623576679,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 55.56286635,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 78.50665474031445,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 36.21240400000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 388.703409,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "dea8057015c54042702a06b8f941fab9ec363570",
          "message": "style: better icons for .err, .out",
          "timestamp": "2026-11-14T09:58:19+07:00",
          "tree_id": "f4edea86bf9c69779dadaa19b05ee82f0e9eb65c",
          "url": "https://github.com/loctvl842/BeastVim/commit/dea8057015c54042702a06b8f941fab9ec363570"
        },
        "date": 1794625121832,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 33.830504950000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.7254393952869258,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 32.886489000000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 35.567923,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "6625fdc08e284f3d82ff35520b4b2d8d14a72ffd",
          "message": "fix(explorer): jump to the open file when search mode ends by leaving the explorer",
          "timestamp": "2026-11-14T11:23:50+07:00",
          "tree_id": "79f93295857d004d4dee2a2f197377a87b71790c",
          "url": "https://github.com/loctvl842/BeastVim/commit/6625fdc08e284f3d82ff35520b4b2d8d14a72ffd"
        },
        "date": 1794638563004,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 49.55709130000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.901213819623666,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 46.876876,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 56.721748000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "1d86204b5f2a4c502f1ca2ffe3abf7ef37955fd9",
          "message": "docs(explorer): codemap and completion notes for project search",
          "timestamp": "2026-11-14T14:26:09+07:00",
          "tree_id": "4eda48aa44217fdf0695e812561b8f4b04cad38a",
          "url": "https://github.com/loctvl842/BeastVim/commit/1d86204b5f2a4c502f1ca2ffe3abf7ef37955fd9"
        },
        "date": 1794641468588,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 47.95065250000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 15.728698210955784,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 37.91275600000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 100.13910800000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "4630d08561eb152463486636a5cb5ea9b95e638d",
          "message": "chore: cleanup test file",
          "timestamp": "2026-11-14T15:53:42+07:00",
          "tree_id": "3e41427fd48b52e336f9bb7e4e730437cf95a585",
          "url": "https://github.com/loctvl842/BeastVim/commit/4630d08561eb152463486636a5cb5ea9b95e638d"
        },
        "date": 1794646443457,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 31.656858450000012,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 2.5550463369707663,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 29.973425000000002,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 38.476136000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "d9bfd415a4800716bb9855d4f2e7e420b7451e2e",
          "message": "feat(review): restore port and token across restarts\n\nClaude Code re-dials the ws://127.0.0.1:<port> and token it first\nconnected with and never rescans lock files, so a restarted Neovim only\ngets its session back by coming up on the same address.\n\nRemember {port, token} per working directory and try them first on\nstart. If the saved port is taken, serve on a fresh address and leave\nthe saved identity to its holder.",
          "timestamp": "2026-11-14T16:43:33+07:00",
          "tree_id": "2723981a0aa3e3b5a210056d34d6b1995eac6614",
          "url": "https://github.com/loctvl842/BeastVim/commit/d9bfd415a4800716bb9855d4f2e7e420b7451e2e"
        },
        "date": 1794649445650,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 32.3006527,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.4600700226394716,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 31.659165,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 33.044324,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "ccda1b0e5c1adbb2ed52f63789435f51e9eaca2a",
          "message": "feat(finder): files changed are previewed as a numbered, tinted diff with the changed words marked\n\nThe preview of a changed file (of a pull request, a commit or a local commit)\nshows old and new line numbers, red and green rows, the exact changed words,\na band per hunk, the count of unchanged lines hidden between hunks and a\nheader with +N -M. Long lines wrap instead of being cut. Other previews give\nthe pane back its window options.",
          "timestamp": "2026-11-16T00:41:48+07:00",
          "tree_id": "ab6b980e53acca2c1c85908c263b8f8cb0797453",
          "url": "https://github.com/loctvl842/BeastVim/commit/ccda1b0e5c1adbb2ed52f63789435f51e9eaca2a"
        },
        "date": 1794764581372,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 48.72643105,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.8390381798978911,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 47.281492,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 50.125576,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "90f67cdccc37e01d4f6c5003a8df8b9543bc2acb",
          "message": "docs(finder): diff preview specs completed; codemap lists the shared diff renderer",
          "timestamp": "2026-11-16T00:52:39+07:00",
          "tree_id": "bba01e2ef3eeeb1af7a745d18fa46885f2dda9c5",
          "url": "https://github.com/loctvl842/BeastVim/commit/90f67cdccc37e01d4f6c5003a8df8b9543bc2acb"
        },
        "date": 1794765249138,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 48.40060305000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.9306132084352529,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 47.006748,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 50.297763,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "1cf2fc1d50e7220c8b0ce58af2d6070f87772177",
          "message": "docs(key): cond spec pair and codemap entry for key/cond.lua",
          "timestamp": "2026-11-17T22:09:26+07:00",
          "tree_id": "169731c9d35a30abf370ec81f556459ea5a4e58e",
          "url": "https://github.com/loctvl842/BeastVim/commit/1cf2fc1d50e7220c8b0ce58af2d6070f87772177"
        },
        "date": 1794928195886,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 35.58413665,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.4224274481699752,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 34.895129000000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 36.557722,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "c6ccd4f90e73db1ddce0c3411321cb23c82f3332",
          "message": "docs(key): key-cond dev spec marked complete",
          "timestamp": "2026-11-17T22:23:59+07:00",
          "tree_id": "32d8ca8ee6aa579c3433bda654988ac9c8f63c1a",
          "url": "https://github.com/loctvl842/BeastVim/commit/c6ccd4f90e73db1ddce0c3411321cb23c82f3332"
        },
        "date": 1794930320175,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 36.5648743,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.5204694652532054,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 35.778092,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 37.561627,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "00a84def0420a3968efc2eb49edd337a72140d30",
          "message": "docs(finder): git-branch-chain pm and dev specs, codemap for the branch sources",
          "timestamp": "2026-11-17T23:42:54+07:00",
          "tree_id": "af54cf3049e1bc5c23d8c6fdceb4ad6cb235223f",
          "url": "https://github.com/loctvl842/BeastVim/commit/00a84def0420a3968efc2eb49edd337a72140d30"
        },
        "date": 1794933847759,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 45.5191005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.6406064274110654,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 44.467863,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 46.90444000000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "90d7331d6450cf5ab1a03e5c538b3a2a21f2f217",
          "message": "docs(finder): gitlab source completed, codemap and chains docs, pm spec mock matches the preview",
          "timestamp": "2026-11-18T02:44:11+07:00",
          "tree_id": "2ae45590ca0611240b94fe3212e137fbd880b7a4",
          "url": "https://github.com/loctvl842/BeastVim/commit/90d7331d6450cf5ab1a03e5c538b3a2a21f2f217"
        },
        "date": 1794967297469,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 44.968888650000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.3475446882462419,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 42.410182000000006,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 48.20787200000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "b7bd363c5d9aa91da09d770c3b8bfd1089265328",
          "message": "refactor: rename all lang plugins suffix .bvim",
          "timestamp": "2026-11-22T14:06:36+07:00",
          "tree_id": "a63f3e33f0f5e5a978c0a9c75964a7073b74f269",
          "url": "https://github.com/loctvl842/BeastVim/commit/b7bd363c5d9aa91da09d770c3b8bfd1089265328"
        },
        "date": 1795331225869,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 33.46007425,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.4188032707450168,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 32.857438,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 34.430716,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "eddc2ec80660ded64f2960d3fa30b3073088443b",
          "message": "docs(coding): note supermaven free tier appears discontinued",
          "timestamp": "2026-11-23T14:14:00+07:00",
          "tree_id": "ae56484313704d2db01444dd08a804487bb660c0",
          "url": "https://github.com/loctvl842/BeastVim/commit/eddc2ec80660ded64f2960d3fa30b3073088443b"
        },
        "date": 1795418064431,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 35.15369990000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.8531091304830024,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 33.984894000000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 37.254104000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "3d90f74b830cbe7ef50b0bb5e4be6f0e9d1eb262",
          "message": "test: drop legacy tests dir, move last fixture, fix stale paths and toast health lint",
          "timestamp": "2026-11-23T17:00:05+07:00",
          "tree_id": "a572eb3f70149a594d5d4aafc6d9db9406e31451",
          "url": "https://github.com/loctvl842/BeastVim/commit/3d90f74b830cbe7ef50b0bb5e4be6f0e9d1eb262"
        },
        "date": 1795620300238,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 49.8379807,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.7249200973204311,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 48.563554,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 51.350395,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "8ae7254df0525f5886bfec9a17e5cf1cc10fcf37",
          "message": "docs(bigfile): codemap entry and dev spec completion record",
          "timestamp": "2026-11-25T23:38:36+07:00",
          "tree_id": "4d11f4ff2c3ff816a332c1afc90dfdc0c8887e1c",
          "url": "https://github.com/loctvl842/BeastVim/commit/8ae7254df0525f5886bfec9a17e5cf1cc10fcf37"
        },
        "date": 1795624797649,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 54.126088300000006,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 2.2207278728974402,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 50.546178000000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 59.627351000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "dbc4cbaa802954e712cd7cb63779b15e5c01c6f0",
          "message": "docs(finder): pm and dev spec for list reflow on terminal resize",
          "timestamp": "2026-12-01T00:01:11+07:00",
          "tree_id": "8afa371fdfcb01af2f0192fbf5536cfe5089d7a3",
          "url": "https://github.com/loctvl842/BeastVim/commit/dbc4cbaa802954e712cd7cb63779b15e5c01c6f0"
        },
        "date": 1796058100386,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 53.494515250000006,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.5637706105486585,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 52.043553,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 54.45206,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "40708c00a4c7fa7212dbe214529b9d432d65f708",
          "message": "docs(nvim-0.13): research reports and migration checklist for nvim 0.13\n\nEleven topic reports (multicursor, vim.ui.img, vim.async, vim.pack\nmanifest, LSP, treesitter, ui2, options, breaking-changes audit, Lua\nstdlib, editor events) plus a README index with priorities, apply-now\nitems and open decisions, and the upstream news/deprecated sources.",
          "timestamp": "2026-12-07T13:05:10+07:00",
          "tree_id": "6c970e03d3226e0f94291b605099ce0520f6fe3a",
          "url": "https://github.com/loctvl842/BeastVim/commit/40708c00a4c7fa7212dbe214529b9d432d65f708"
        },
        "date": 1796623560259,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 34.02870419999999,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.5089675928329503,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 33.277839,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 35.150073000000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "committer": {
            "email": "loclepnvx@gmail.com",
            "name": "loctvl842",
            "username": "loctvl842"
          },
          "distinct": true,
          "id": "4600c1709adfb793a5a3d3f21830daa3c950516a",
          "message": "fix(log): q also deletes the log buffer so it leaves the buffer list",
          "timestamp": "2026-12-13T12:10:03+09:00",
          "tree_id": "0a883a7be65e0e796362c0487f83f1499bde085a",
          "url": "https://github.com/loctvl842/BeastVim/commit/4600c1709adfb793a5a3d3f21830daa3c950516a"
        },
        "date": 1797255158139,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 51.543510350000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 17.700920993196174,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 42.044509,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 109.99699900000002,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "137ab5142fc40a9eaa185ea5a8c8713063ae0e94",
          "message": "Merge pull request #4 from loctvl842/fix/ci-lint-test\n\nfix(ci): make Lint and Test pass on nvim 0.13",
          "timestamp": "2026-12-14T21:58:42+07:00",
          "tree_id": "a7c55aacd39797bb8c818ed8f7c77f7cde7d0cb3",
          "url": "https://github.com/loctvl842/BeastVim/commit/137ab5142fc40a9eaa185ea5a8c8713063ae0e94"
        },
        "date": 1797260347238,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 60.210420500000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.0963735465311129,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 58.863317,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 63.254871,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "c4a95fa294870aa447b6a347f60c64f49c7da2f8",
          "message": "Merge pull request #3 from loctvl842/feat/packer-logging\n\nfeat(packer): log through Log",
          "timestamp": "2026-12-14T22:09:59+07:00",
          "tree_id": "2cf199d6ea8f18a6ca1f117da41431641e71b87a",
          "url": "https://github.com/loctvl842/BeastVim/commit/c4a95fa294870aa447b6a347f60c64f49c7da2f8"
        },
        "date": 1797261026736,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 39.64339615,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 0.428019503279966,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 39.179268,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 40.706086,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "2906a4994df85087fc045b8efdf656d9fcbb4c49",
          "message": "Merge pull request #6 from loctvl842/feat/beast-command\n\nfeat(command): one :Beast <lib> <action> command",
          "timestamp": "2026-12-14T23:51:43+07:00",
          "tree_id": "4065e2c0a1c4571e2baf5f551751ae45413a7f3d",
          "url": "https://github.com/loctvl842/BeastVim/commit/2906a4994df85087fc045b8efdf656d9fcbb4c49"
        },
        "date": 1797267122015,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 38.347082300000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 3.195213788965089,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 36.418919,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 50.811597,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "0d735d473ea0b03ada1c641507e91d98c3bce61a",
          "message": "Merge pull request #7 from loctvl842/feat/finder-idle\n\nfeat(finder): finder.idle() and idle-aware test waits, suite 360s to 182s",
          "timestamp": "2026-12-15T00:28:01+07:00",
          "tree_id": "c848731d8907be6f56b3d8f3feff2a675e943acc",
          "url": "https://github.com/loctvl842/BeastVim/commit/0d735d473ea0b03ada1c641507e91d98c3bce61a"
        },
        "date": 1797269304826,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 60.22346354999999,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.9321638596990698,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 58.183065000000006,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 64.979044,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "005d891404c0c99955f09ce9854b178804466cd9",
          "message": "Merge pull request #8 from loctvl842/feat/parallel-specs\n\nfeat(test): make test-parallel, one process per spec file",
          "timestamp": "2026-12-15T00:38:06+07:00",
          "tree_id": "030980a5d424de29f35b6b22c7a79736a90cb7d8",
          "url": "https://github.com/loctvl842/BeastVim/commit/005d891404c0c99955f09ce9854b178804466cd9"
        },
        "date": 1797269909314,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 65.30205275,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 1.2876136963629907,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 62.772533,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 68.022263,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "217f012123f00768f0aa19528e59b3396f019bd7",
          "message": "Merge pull request #9 from loctvl842/fix/beast-log-view\n\nfix(log): make the filtered :Beast log view render, and log the session start under beast",
          "timestamp": "2026-12-15T00:50:56+07:00",
          "tree_id": "e2f68992a09ba37014d0ace618ae8e2d0514ba1a",
          "url": "https://github.com/loctvl842/BeastVim/commit/217f012123f00768f0aa19528e59b3396f019bd7"
        },
        "date": 1797270680985,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 57.896802099999995,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) stddev",
            "value": 4.301119851862425,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 54.274264,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) max",
            "value": 67.53621600000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "8c70cd39c3957b771c1ed08a92c3260d62c5bac8",
          "message": "Merge pull request #10 from loctvl842/fix/bench-alert-noise\n\nci(bench): publish only mean and min and alert at 150% to ignore runner noise",
          "timestamp": "2026-12-15T00:59:39+07:00",
          "tree_id": "0f1039a8e76d51e9418f81bb51e985ddceac1c99",
          "url": "https://github.com/loctvl842/BeastVim/commit/8c70cd39c3957b771c1ed08a92c3260d62c5bac8"
        },
        "date": 1797271203461,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 42.19911275000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 41.347321,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "2e58a29db734a3d6796a5fd1b7b9a4e2c6eb2034",
          "message": "Merge pull request #11 from loctvl842/fix/statuscolumn-window-foldlevel\n\nfix(statuscolumn): stamp window defaults when a file first enters a window",
          "timestamp": "2026-12-15T01:19:13+07:00",
          "tree_id": "98a6c43858d7102f9b16c92cb6b1b28337294598",
          "url": "https://github.com/loctvl842/BeastVim/commit/2e58a29db734a3d6796a5fd1b7b9a4e2c6eb2034"
        },
        "date": 1797272374918,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 40.1376604,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 38.00629000000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "91cea24c792183e6df6e349f2d8338047636edbf",
          "message": "Merge pull request #11 from loctvl842/fix/statuscolumn-window-foldlevel\n\nfix(statuscolumn): stamp window defaults when a file first enters a window",
          "timestamp": "2026-12-15T01:19:13+07:00",
          "tree_id": "497d0d502ff6decccb5183ca68707479bea0f42d",
          "url": "https://github.com/loctvl842/BeastVim/commit/91cea24c792183e6df6e349f2d8338047636edbf"
        },
        "date": 1797426291255,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 41.24541115000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 39.810876,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "615b81edbbbd0cc4850ddd2a881d896332aa8013",
          "message": "Merge pull request #13 from loctvl842/fix/session-restart\n\nfix(session): coexist with nvim 0.13 :restart and stop clobbering richer sessions",
          "timestamp": "2026-12-16T21:12:29+07:00",
          "tree_id": "cf82185001b72ccf615ba260973e2310caf84693",
          "url": "https://github.com/loctvl842/BeastVim/commit/615b81edbbbd0cc4850ddd2a881d896332aa8013"
        },
        "date": 1797430379883,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 50.34102845,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 46.297982000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "ba13993f50cb9119ac25c0262cf8803a7b943f8e",
          "message": "Merge pull request #12 from loctvl842/docs/nvim-013-tracker\n\ndocs(nvim-0.13): add per-lib upgrade tracker",
          "timestamp": "2026-12-16T21:17:57+07:00",
          "tree_id": "1a3031a616258102791550a72ce585334272505f",
          "url": "https://github.com/loctvl842/BeastVim/commit/ba13993f50cb9119ac25c0262cf8803a7b943f8e"
        },
        "date": 1797430706130,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 59.298582249999995,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 56.708026000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "35b7a71a25e342b7cf4639dc064d86b19db89474",
          "message": "Merge pull request #14 from loctvl842/fix/flaky-diff-perf-spec\n\nfix(test): time diff rows perf spec by CPU time instead of wall clock",
          "timestamp": "2026-12-21T21:29:13+07:00",
          "tree_id": "73202c5856db7086a207cba524909ede551f4817",
          "url": "https://github.com/loctvl842/BeastVim/commit/35b7a71a25e342b7cf4639dc064d86b19db89474"
        },
        "date": 1797863377455,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 55.871928350000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 43.951181000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "1d9de5e4d0c455ff6dda79aca2e3ad3e46a1fb66",
          "message": "Merge pull request #15 from loctvl842/feat/explorer-013-cleanup\n\nfeat(explorer): 0.13 cleanup, disable builtin dir plugin and drop 0.12 leftovers",
          "timestamp": "2026-12-21T21:45:41+07:00",
          "tree_id": "b262d06b6485291f9e556804812b23d5291db858",
          "url": "https://github.com/loctvl842/BeastVim/commit/1d9de5e4d0c455ff6dda79aca2e3ad3e46a1fb66"
        },
        "date": 1797864369991,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 62.468338700000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 57.80041700000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "70c7a39573e2a051cf1704658e7b2df6788bfa6c",
          "message": "Merge pull request #18 from loctvl842/feat/explorer-live-git\n\nfeat(explorer): keep git markers live without focus",
          "timestamp": "2026-12-21T22:48:54+07:00",
          "tree_id": "77b982e2603a1b873d598d98cbfd93313585c79e",
          "url": "https://github.com/loctvl842/BeastVim/commit/70c7a39573e2a051cf1704658e7b2df6788bfa6c"
        },
        "date": 1797868158677,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 57.81724255000002,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 43.840393000000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "4297dbc6af4a9bc45fdb77b56abcb2534d45bf10",
          "message": "Merge pull request #17 from loctvl842/feat/explorer-window-pin\n\nfeat(explorer): pin the explorer window so :only keeps it",
          "timestamp": "2026-12-21T22:52:06+07:00",
          "tree_id": "6b5fe9e2b51726bc9b7711db19ec340a66315769",
          "url": "https://github.com/loctvl842/BeastVim/commit/4297dbc6af4a9bc45fdb77b56abcb2534d45bf10"
        },
        "date": 1797868351610,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 59.165626500000016,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 46.51551800000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "e5f92cb3ed964a813cff9ff8b45030f738be6d75",
          "message": "Merge pull request #19 from loctvl842/feat/explorer-async-fs-ops\n\nfeat(explorer): run copy, move, delete and trash in the background",
          "timestamp": "2026-12-21T23:27:01+07:00",
          "tree_id": "de670c83b949e8c0cefb610ccece8a6abeba2901",
          "url": "https://github.com/loctvl842/BeastVim/commit/e5f92cb3ed964a813cff9ff8b45030f738be6d75"
        },
        "date": 1797870450744,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 56.038766300000006,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 54.165378,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "033a73befd397a1250acf017a96a9da785f6307b",
          "message": "Merge pull request #20 from loctvl842/feat/explorer-bcd-project-dir\n\nfeat(explorer): give every file its project as a buffer-local directory",
          "timestamp": "2026-12-21T23:35:04+07:00",
          "tree_id": "da7f2d291d786785ca8495004d7765193561ccf3",
          "url": "https://github.com/loctvl842/BeastVim/commit/033a73befd397a1250acf017a96a9da785f6307b"
        },
        "date": 1797870945737,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 38.10484785,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 37.1546,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "fd9058eae1930f2f65cd5eda5f945c6c591e5d0a",
          "message": "Merge pull request #22 from loctvl842/fix/explorer-worktree-live-git\n\nfix(explorer): live git markers in worktrees and submodules",
          "timestamp": "2026-12-22T18:44:43+07:00",
          "tree_id": "54cbc557b240ae4fad0d31729298be418867373f",
          "url": "https://github.com/loctvl842/BeastVim/commit/fd9058eae1930f2f65cd5eda5f945c6c591e5d0a"
        },
        "date": 1797939907600,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 42.06977215000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 41.117939,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "bbcd5d5254a816a16d5c82f5e546764a85a23674",
          "message": "Merge pull request #23 from loctvl842/feat/git-nvim-013\n\nfeat(git): neovim 0.13 upgrade - Toast notices, diagnostic log, buf autocmd key",
          "timestamp": "2026-12-23T12:15:02+07:00",
          "tree_id": "b462b327d679f55ad82773a8d9d3ee8b7b38af21",
          "url": "https://github.com/loctvl842/BeastVim/commit/bbcd5d5254a816a16d5c82f5e546764a85a23674"
        },
        "date": 1798002945258,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 36.96623555000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 36.03544900000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "fb5707268809498d30616afb4c014868bb293adb",
          "message": "Merge pull request #24 from loctvl842/feat/finder-nvim-013\n\nrefactor(finder): Neovim 0.13 upgrade",
          "timestamp": "2026-12-23T12:31:24+07:00",
          "tree_id": "02c512cdd237a156f1c5027067e87bd7b5ed9176",
          "url": "https://github.com/loctvl842/BeastVim/commit/fb5707268809498d30616afb4c014868bb293adb"
        },
        "date": 1798003911493,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 45.224515000000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 43.893271000000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "b0aa4823a700db40e905938bea73db985ec86c17",
          "message": "Merge pull request #25 from loctvl842/feat/git-live-signs\n\nfeat(git): signs follow git add, commit and switch live",
          "timestamp": "2026-12-23T12:58:13+07:00",
          "tree_id": "53c281570545410a4833450f143f0c8916264956",
          "url": "https://github.com/loctvl842/BeastVim/commit/b0aa4823a700db40e905938bea73db985ec86c17"
        },
        "date": 1798005518105,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 58.30633505000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 45.979645,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "b956b5960e274dc93937de5d3c6db42d61ef1bd1",
          "message": "Merge pull request #27 from loctvl842/feat/messages-nvim-013\n\nrefactor(messages): drop the nvim 0.12 path and log a failed ui2 enable",
          "timestamp": "2026-12-23T13:27:55+07:00",
          "tree_id": "543a2a7a5e6b2caf408747b71c646d5f3d3709d2",
          "url": "https://github.com/loctvl842/BeastVim/commit/b956b5960e274dc93937de5d3c6db42d61ef1bd1"
        },
        "date": 1798007303530,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 68.26328025000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 44.563259,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "229676033220cb49238784bf32a136fd7a4ad4bf",
          "message": "Merge pull request #26 from loctvl842/feat/finder-async-requests\n\nrefactor(finder): run the GitHub, GitLab and git requests as vim.async tasks",
          "timestamp": "2026-12-23T13:29:40+07:00",
          "tree_id": "bc0a1b1454bb29aa536cf4e4d9cb72297e5aad85",
          "url": "https://github.com/loctvl842/BeastVim/commit/229676033220cb49238784bf32a136fd7a4ad4bf"
        },
        "date": 1798007405241,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 48.52675925000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 46.495119,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "c0a452b9be850ed3f44b3e879dff0a723d9721d2",
          "message": "Merge pull request #28 from loctvl842/docs/nvim-013-explorer-done\n\ndocs(nvim-0.13): mark the explorer lib done",
          "timestamp": "2026-12-24T12:13:56+07:00",
          "tree_id": "d72d2d91344463b9388f0621d7f67bcd8c9edfac",
          "url": "https://github.com/loctvl842/BeastVim/commit/c0a452b9be850ed3f44b3e879dff0a723d9721d2"
        },
        "date": 1798089260760,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 48.8326147,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 46.38798800000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "0d445388ec5f1d55a2f75ced078fe610cdbe6764",
          "message": "Merge pull request #29 from loctvl842/feat/searchcount-nvim-013\n\nrefactor(searchcount): fix the health check and drop the deprecated on_line",
          "timestamp": "2026-12-24T13:16:17+07:00",
          "tree_id": "89d929ba15bfd8887f8d6e7bac00606529d75d03",
          "url": "https://github.com/loctvl842/BeastVim/commit/0d445388ec5f1d55a2f75ced078fe610cdbe6764"
        },
        "date": 1798093001587,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 37.05582075,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 35.413143,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "861b7dac3e807a2b19cc228fb882c7dfdca6ac72",
          "message": "Merge pull request #31 from loctvl842/fix/finder-diff-spec-flaky\n\ntest(finder): make the diff coloring speed spec machine independent",
          "timestamp": "2026-12-24T13:24:24+07:00",
          "tree_id": "d7d36716ee9dc5150941adc1c84e911703aa55d4",
          "url": "https://github.com/loctvl842/BeastVim/commit/861b7dac3e807a2b19cc228fb882c7dfdca6ac72"
        },
        "date": 1798093487830,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 36.915217950000006,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 36.067647,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "79dbd7541b134c1ea654beaf222360a9f494fc55",
          "message": "Merge pull request #30 from loctvl842/feat/statusline-nvim-013\n\nfix(statusline): escape % in fragment text, faster redraw, 0.13 review",
          "timestamp": "2026-12-24T13:24:43+07:00",
          "tree_id": "af69d8fa02111bc674527de22ef467b56c47aa2d",
          "url": "https://github.com/loctvl842/BeastVim/commit/79dbd7541b134c1ea654beaf222360a9f494fc55"
        },
        "date": 1798093509781,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 46.83585275000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 45.697108,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "702ffe9689e326a266989ab129e9043e0d34d7cc",
          "message": "Merge pull request #33 from loctvl842/feat/bigfile-nvim-013\n\nperf(bigfile): cheaper check for special buffers and a truthful health check",
          "timestamp": "2026-12-25T12:41:21+07:00",
          "tree_id": "b125d60ce6f199a8f1dacb3f6a5d35aa0f57351d",
          "url": "https://github.com/loctvl842/BeastVim/commit/702ffe9689e326a266989ab129e9043e0d34d7cc"
        },
        "date": 1798177305851,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 52.035856750000015,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 49.111068,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "741634c0a744d80dcd321cb1498e63edb583ffe5",
          "message": "Merge pull request #34 from loctvl842/feat/mason-lsp-nvim-013\n\nfeat(mason,lsp): Neovim 0.13 upgrade (tests, Toast, Log, native capabilities)",
          "timestamp": "2026-12-25T13:04:17+07:00",
          "tree_id": "2ce912a18746680c306d4718584a720fa5d35e07",
          "url": "https://github.com/loctvl842/BeastVim/commit/741634c0a744d80dcd321cb1498e63edb583ffe5"
        },
        "date": 1798178686325,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 55.741399500000014,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 55.048708000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "3d5fb5c22b588dc5796e7343cf5601aad36375ca",
          "message": "Merge pull request #35 from loctvl842/feat/lsp-native-roots\n\nrefactor(lsp): find a server root with vim.fs.root",
          "timestamp": "2026-12-25T13:17:33+07:00",
          "tree_id": "abb8dd7f57f6aae51cee2f0cc2b19b411116fdd3",
          "url": "https://github.com/loctvl842/BeastVim/commit/3d5fb5c22b588dc5796e7343cf5601aad36375ca"
        },
        "date": 1798179482186,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 58.2108202,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 56.644677,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "8d16b085571d1e5cde387e19765840d6524213bb",
          "message": "Merge pull request #36 from loctvl842/feat/tabline-nvim-013\n\nperf(tabline): neovim 0.13 upgrade",
          "timestamp": "2026-12-25T23:31:40+07:00",
          "tree_id": "d2a02f6c8176d705f1c4665d5635ad9192a0650d",
          "url": "https://github.com/loctvl842/BeastVim/commit/8d16b085571d1e5cde387e19765840d6524213bb"
        },
        "date": 1798216334091,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 38.2498947,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 37.330384,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "d63dd97cb2ab22724d0f8db10a065d74aec849e4",
          "message": "Merge pull request #32 from loctvl842/feat/treesitter-nvim-013\n\nfeat(treesitter): neovim 0.13 upgrade",
          "timestamp": "2026-12-25T23:31:58+07:00",
          "tree_id": "ede4b856ea03e4978d7bb6dec73f27ae9d925591",
          "url": "https://github.com/loctvl842/BeastVim/commit/d63dd97cb2ab22724d0f8db10a065d74aec849e4"
        },
        "date": 1798216353082,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 39.770937,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 38.455835,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "4372cd7a236d12e8e94c802599818cd41e76ff18",
          "message": "Merge pull request #37 from loctvl842/feat/indent-nvim-013\n\nfeat(indent): neovim 0.13 upgrade",
          "timestamp": "2026-12-25T23:32:22+07:00",
          "tree_id": "962e90d995500913bd84053390509b55bc081569",
          "url": "https://github.com/loctvl842/BeastVim/commit/4372cd7a236d12e8e94c802599818cd41e76ff18"
        },
        "date": 1798216367534,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 53.852853999999994,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 51.303674,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "45dc533cdee42ead8cc744a234b7a5cd33532949",
          "message": "Merge pull request #38 from loctvl842/feat/packer-nvim-013\n\nfeat(packer): neovim 0.13 upgrade, faster first window and a cancellable update probe",
          "timestamp": "2026-12-25T23:32:38+07:00",
          "tree_id": "c3486f5f40115037b8f68fa37491ed835d5b06fe",
          "url": "https://github.com/loctvl842/BeastVim/commit/45dc533cdee42ead8cc744a234b7a5cd33532949"
        },
        "date": 1798216383432,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 47.95356155,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 44.651272000000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "cc4e895678a28fc191fc11e593a924fbb952e059",
          "message": "Merge pull request #39 from loctvl842/feat/packer-install-logo\n\nfeat(packer): install page with a logo filled by the vim.pack progress",
          "timestamp": "2026-12-26T01:33:38+07:00",
          "tree_id": "16f8e2a97cedeb690aca7852275f0109987495e7",
          "url": "https://github.com/loctvl842/BeastVim/commit/cc4e895678a28fc191fc11e593a924fbb952e059"
        },
        "date": 1798223642608,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 55.63645115,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 54.68448200000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "e6fe6cdb8435bb41b74e13f6dfc1ac3aa72b250d",
          "message": "Merge pull request #40 from loctvl842/feat/packer-logo-small\n\nfix(packer): install logos for short terminals",
          "timestamp": "2026-12-26T03:15:44+07:00",
          "tree_id": "55d94b3abadc842403dbfa8e68947298bc8f21ea",
          "url": "https://github.com/loctvl842/BeastVim/commit/e6fe6cdb8435bb41b74e13f6dfc1ac3aa72b250d"
        },
        "date": 1798229769812,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 46.332653699999995,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 42.794774000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "035b9e53d8cd8d9bd86a38fa948a8b05c65c1b5f",
          "message": "Merge pull request #41 from loctvl842/feat/statuscolumn-nvim-013\n\nfeat(statuscolumn): Neovim 0.13 upgrade",
          "timestamp": "2026-12-27T17:47:03+07:00",
          "tree_id": "c80ef6c15c4e2bd35feff8b1613e26ec07f9fbb4",
          "url": "https://github.com/loctvl842/BeastVim/commit/035b9e53d8cd8d9bd86a38fa948a8b05c65c1b5f"
        },
        "date": 1798368449596,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 52.944364300000004,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 51.254417000000004,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "03655b804c0e69c5faa773a15c188640e6324cc6",
          "message": "Merge pull request #43 from loctvl842/fix/context-highlight-spec\n\ntest(treesitter): give the context highlight spec its own queries",
          "timestamp": "2026-12-28T12:24:19+07:00",
          "tree_id": "0ffa9646270a9b77307185695f147b8821d270cd",
          "url": "https://github.com/loctvl842/BeastVim/commit/03655b804c0e69c5faa773a15c188640e6324cc6"
        },
        "date": 1798435484665,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 57.413295649999995,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 55.29634300000001,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "cbc3dd7cae59f5a90bd96e1bc53be82347bc1f9d",
          "message": "Merge pull request #42 from loctvl842/fix/finder-background-work\n\nfix(finder): stop background work stalling, replace beast.libs.async with vim.async",
          "timestamp": "2026-12-28T12:24:34+07:00",
          "tree_id": "1ec98ff394c369ae97ae563ef6a925e785bdde88",
          "url": "https://github.com/loctvl842/BeastVim/commit/cbc3dd7cae59f5a90bd96e1bc53be82347bc1f9d"
        },
        "date": 1798435499482,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 52.7895972,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 39.049057000000005,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "1cab64aa6489955f0e487346a9fb40ba1f64a1bf",
          "message": "Merge pull request #44 from loctvl842/fix/window-zoom-resize\n\nfix(window): zoom survives a resize and never leaves cmdheight stuck",
          "timestamp": "2026-12-31T20:06:05+07:00",
          "tree_id": "3c75ead5ff18a2099a633f6936a9e8b56e2ca8d5",
          "url": "https://github.com/loctvl842/BeastVim/commit/1cab64aa6489955f0e487346a9fb40ba1f64a1bf"
        },
        "date": 1798722392225,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 55.839308800000005,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 54.166894,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "57afabf0b509384ff53051ec1d7e85e4f2507add",
          "message": "Merge pull request #45 from loctvl842/fix/treesitter-query-compat\n\nfix(treesitter): install only queries that compile against the parser",
          "timestamp": "2026-12-31T22:09:41+07:00",
          "tree_id": "7e4ae8e6c10bf696024f10c2a46b002da28c3e13",
          "url": "https://github.com/loctvl842/BeastVim/commit/57afabf0b509384ff53051ec1d7e85e4f2507add"
        },
        "date": 1798729804874,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 46.48895934999999,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 45.196566,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "180f00bef0cd60a3d837f6d34e0fe7d4c6cec86a",
          "message": "Merge pull request #46 from loctvl842/feat/nvim013-image\n\nfix(image): place and redraw previews correctly, use vim.ui.img for PNG",
          "timestamp": "2026-12-31T22:13:25+07:00",
          "tree_id": "e5ee1d9ed078d2837ccce7805e8f410dd7313591",
          "url": "https://github.com/loctvl842/BeastVim/commit/180f00bef0cd60a3d837f6d34e0fe7d4c6cec86a"
        },
        "date": 1798730024318,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 40.420872949999996,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 38.799559,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "a90f71ab5529e566fcca0c1c0d654193432426fc",
          "message": "Merge pull request #47 from loctvl842/feat/markdown\n\nfeat(markdown)!: draw markdown with beast.libs.markdown, replacing markview.nvim",
          "timestamp": "2027-01-01T09:29:38+07:00",
          "tree_id": "97e13fc6fdd9fc21de7bb85f2b34e61deff817ba",
          "url": "https://github.com/loctvl842/BeastVim/commit/a90f71ab5529e566fcca0c1c0d654193432426fc"
        },
        "date": 1798770599125,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 41.8912301,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 40.401652000000006,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "e3c31a7ccf8c2cfcec0d74799b1a014204964924",
          "message": "Merge pull request #48 from loctvl842/perf/startup\n\nperf: cut startup time",
          "timestamp": "2027-01-01T10:26:49+07:00",
          "tree_id": "0d05ceee6ef14e24d4a3ee06403dfcf4ff4b6cbc",
          "url": "https://github.com/loctvl842/BeastVim/commit/e3c31a7ccf8c2cfcec0d74799b1a014204964924"
        },
        "date": 1798774030830,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 35.02696449999999,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 33.39575,
            "unit": "ms"
          }
        ]
      },
      {
        "commit": {
          "author": {
            "email": "loclepnvx@gmail.com",
            "name": "ON NO",
            "username": "loctvl842"
          },
          "committer": {
            "email": "noreply@github.com",
            "name": "GitHub",
            "username": "web-flow"
          },
          "distinct": true,
          "id": "654b7bec4e58cbe84ccd3859c65fc4fe5da59b46",
          "message": "Merge pull request #49 from loctvl842/feat/markdown-table-wrap\n\nfeat(markdown): wrap the cells of tables wider than the window",
          "timestamp": "2027-01-01T12:40:35+07:00",
          "tree_id": "b4707277289ff147201734154beaf19b3ace3bc2",
          "url": "https://github.com/loctvl842/BeastVim/commit/654b7bec4e58cbe84ccd3859c65fc4fe5da59b46"
        },
        "date": 1798782059172,
        "tool": "customSmallerIsBetter",
        "benches": [
          {
            "name": "BeastVim startup (warm) mean",
            "value": 56.69676220000001,
            "unit": "ms"
          },
          {
            "name": "BeastVim startup (warm) min",
            "value": 31.977931,
            "unit": "ms"
          }
        ]
      }
    ]
  }
}