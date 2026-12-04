# Nightly red, diagnosis 2026-12-04

Issues: #516 (nightly red), #491 (no nightly success for two weeks), #510, #511, #512, #513.
Runs read: nightly 47268868142 (2026-12-04, sha 6ee2276), 47024601006 (12-03, sha 14ee1a0), 46754036962 (12-01, sha 948f4c7),
46437919480 (11-30, sha 596e1e7). Job logs and the `perf_core.json` artifact of 47268868142 were read with `gh`.
Master at the time of this note: 23c924d (worktree `nightly-red`).

## What the red nights are

| Job | Night | Outcome | Cause |
|---|---|---|---|
| perf-map (map speed) | 11-30, 12-01, 12-03, 12-04 | failure, every night | The `Measure` step hit its 45-minute limit while the measure was still running. No row was printed, and `perf.json` was never written. Phases that finished before the limit (12-01 / 12-03): fill 1,301 s / 2,294 s, chunk lines 3 s / 4 s, tile frames 166 s / 227 s, builds 51 s / 70 s, season swaps 801 s (12-01; still running at the limit on 12-03). Nothing after the swaps was reached. |
| perf-core (core speed) | 11-30, 12-01, 12-03, 12-04 | failure, every night | One row fails: `preview_leg_ms`. Over the limit each time (see the table). The job otherwise runs to the end (54 min on 12-04, AI rows 2,214 s). |
| soak ranges | 12-04 | success | The one over-limit soak row (`the AI season, worst ms`, 475 against 400) is listed as known over (#510), so it does not fail the job. |
| soak (9 shards) | 12-04 | success | |
| nightly report | 12-04 | success | It commented on #516 as designed. |

The runs of 11-16 to 11-29 ended `cancelled`. Commit 596e1e7 (11-30) split the old single 30-minute job into perf-map (60) and
perf-core (90). The cancelled nights were that 30-minute job being stopped at its limit. The concurrency group already keys
scheduled runs by event name (`godot-${event}-${sha on master}`), so a push cannot cancel the nightly run (#491, third point).

## Diagnosis table

Limits are the budget values times `--cpu-scale=2.0` (the CI runner factor, as the workflow comment says).

| Row | Measured (CI, 12-04 unless noted) | Limit (scaled) | Real slowdown or wrong limit? | Changed since it last passed |
|---|---|---|---|---|
| perf-map: all rows (`Measure` step timeout) | no row measured; step killed at 45 min on 4 nights | step 45 min | Not a row problem: a wall-time limit too short for the measure (fill alone 22 to 38 min on the runner). | 596e1e7 (11-30) set the 45-minute step and 60-minute job; the map job has not finished a run since. |
| perf-core: `preview_leg_ms` | 4.73 (12-04); 6.63 (12-03); 5.10 (12-01); 7.43 (11-30). Mean 3.83 on 12-04. | 4.00 (raw 2.00) | Real, and not a runner effect. The spec (moves-build-spec section 9) expects about 0.5 ms mean. Measured here, on this PC and with no scale: worst 6.17, mean 4.83 (perf_core `--only=moves`), over the raw limit 2.00 by 3x. | Not measured in isolation. Commits touching the path since 596e1e7: 19bb25e (give up a full-goal march, MarchLeg), a11bda0 (reach, #522), d450bbc (fog words, #509), 82eb894 / 6c1d3d2 / e960a01 (battle hold-off in MarchLeg._refuse). A bisect was not possible (the `git archive` of 596e1e7 lacked the font files, and the probe could not load PerfFixture from it). |
| perf-core: `tile_view_ms` (known over, #511) | 298 (limit 2) | 2 | Real (the food line recomputes the country's 4-season worth per cold call, 9,682 hexes). Known over, not failing. | Since 11-30: 466, 319, 369, 298 (noisy, no clear trend). |
| perf-core: `tile_army_ms` (known over, #511) | 9.07 (limit 4) | 4 | Real, cause not found (#511 says 0.27 ms alone, 7.6 ms in a full run). Known over, not failing. | |
| perf-core: `ai_season_ms`, `ai_season_worst_ms`, `ai_seat_ms`, `ai_seat_worst_ms`, `ai_step_worst_ms` (known over, issue 0) | 49,034 / 51,828 / 817 / 4,797 / 1,078 | 6,000 / 10,000 / 100 / 300 / 16 | Real on a loaded machine (K24a note). The rows name issue 0, which is not an issue. Known over, not failing. | |
| perf-core: `season_ms`, `production_ms`, `people_ms`, `cache_build_ms`, `battles_ms`, `sieges_ms`, `movement_ms`, `supply_cold_ms`, `cost_field_ms`, and about 25 more (known over) | see the 12-04 log | | Real, all listed as known over with an issue. Not failing. | |
| soak: `the AI season, worst ms` (#510) | 475 (range <= 400) | 400 | Real: #510 has the shards at 345-390 ms on faster runners and 450-525 ms on slower ones, against 400. Known over under #510, so the run is green. | 510 was red on every reported night since 11-23; the 12-04 soak-ranges job is green through the known-over entry. |
| #512 `owner_change_frame_ms`, `owner_change_200_ms` | not measured by CI (the map job never reaches it) | 16 / 50 (the issue text quotes these times 2 on GitHub) | Real per the issue (about 40 ms owner index rebuild over 122,018 hexes, plus 16 ms `Capitals.follow` on the made-up map). Not verified here. | |
| #513 peace step | 12-04: `peace` worst 530.5 ms, mean 9.0 ms; `works_card` worst 1,078 ms, mean 88.8 ms | step limit 16 (`ai_step_worst_ms`, known over) | Real spikes, not a single step kind. The 1,933 ms in the issue is from an earlier run, not 12-04. | |

## What was fixed

1. `.github/workflows/godot.yml`, job `perf-map`: job `timeout-minutes` 60 to 165, step `Measure` 45 to 150, plus a comment
   with the phase times. No limit on a measured row changed. The CPU and memory rows still fail the job as before.
   This was not verified by a run: the map measure needs xvfb and cannot run on this Windows machine (no windowed runs).
   The first nightly after this merge is the check. If it finishes, tighten both limits to the measured total.
2. No game code changed, so no tests were touched. `python tools/lint_godot.py`: 1041 files, 0 findings.
3. No budget or known-over entry changed (no limit was raised).

## What remains (not built, proposals)

- **`preview_leg_ms` (perf-core, the only hard failure).** Probe breakdown of a cold `MovePreview.to`, 50 goals on north Italy
  (scratch probe, not in the repo): `march_check` 0.5 ms mean, `Movement.plan` 1.05 ms, `route_words` 1.05 ms (its supply end,
  odds, leg and risks), and about 0.7 ms in `to()` itself (`Words.place`, the fog-safe reason, the table store).
  The spec's own fallback (moves-build-spec section 9): the leg reuses the plan's first `walk_plan` stop and computes the
  risks only for the hovered hex. Proposal: build that (MV-follow-up), then re-measure. Raising the limit or adding a
  known-over entry would hide a 3x-over-budget row, so neither is proposed as the fix. Owner decision if the spec's fallback is
  not wanted now: a known-over entry with a new issue, as the other rows do.
- **#511 tile view food line.** The cold call recomputes the country's four-season worth over 9,682 hexes; the fix is a per-country
  worth kept in the view cache across the hexes of one version, or the hex's own food only (issue 410's fallback). A design
  choice for the planning session (which numbers the hex shows); not built.
- **#511 `tile_army_ms`.** Needs a profile in a full run (9.07 ms there, 0.27 ms alone); not built.
- **#512 owner transfer.** Replace the full owner-index rebuild with an incremental update, and make `Capitals.follow` use a
  per-capital pointer instead of the scan. Both change core state code; the perf-map row cannot be measured until the map job
  finishes. Not built.
- **#513 peace and works spikes.** Profile the 530 ms peace step and the 1,078 ms `works_card` step in a quiet run (the spikes
  are rare: mean 9 and 89 ms). Possibly GC. Not built.
- **#510 soak AI season.** Known over and not failing. The mechanism exists; the owner's accepted limit is the open choice.
- **Budget hygiene.** Several known-over entries name issue 0 (`ai_season_ms`, `ai_season_worst_ms`, `ai_seat_ms`,
  `ai_seat_worst_ms`, `ai_step_worst_ms`, `ai_brief_ms`, `land_seen_ms`). Known over needs an open issue; the planning session
  should raise one for each (or tie them to #513 where it fits).
- **#491 done-when.** Not met yet: the map job has not been timed in CI with the new limits. Pushes already cannot cancel the nightly.
