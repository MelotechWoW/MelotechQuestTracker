# Quest Tracker readiness review

## Optional completion tracking

WoW reports current readiness but the watch list does not distinguish a new completion from a manually tracked turn-in. Observe only watched quests on quest log updates, reset observations on watch changes and use the native removal API after combat. No polling or interaction hooks are needed.

Reviewed 2026-12-30 for WoW Forever 1.60.1.71619, interface 16001.
The accepted baseline is 0.2.14 at 0df18b9. The local candidate is 0.2.15.

## Decision

Hold 1.0. A player observed a Blizzard blocked-action popup attributed to
MelotechQuestTracker after choosing Untrack in the quest context menu. The
available taint log predates the report. No matching saved diagnostic was found.
The candidate removes temporary stack recording and does not claim to fix the
incident. Reproduce with a fresh client baseline and a development build, compare
mouse and gamepad paths, and isolate any failing callback before shipping.

The simulated removal check passed. Clearing a title and releasing its row
removed the bold layer and restored spacing. Reusing the row for another quest
displayed the new title with one hook. This checks the layout after removal.
Only the client can verify the protected action itself.

## Native behavior and cleanup

- WoW owns quest ordering, row sizes, item actions, selection, navigation,
  menus, bindings and drag handling. No custom input handler or idle timer.
- AnchorBlock attaches one secure SetText callback per pooled title. Formatting
  precedes native height measurement. EndLayout reconciles active rows and hides
  stale overlays. A second font pass supplies weight without changing font metrics.
- Width is a shared Objective Tracker setting. It resizes module headers and
  artwork as well as the container. AddModule handles late arrivals. Test
  non-quest sections and competing skins before release.
- AnchorSelectionFrame adjusts only the expected native points. Combat defers
  width and artwork changes. Disabled hooks remain installed but should be inert.
  The pool retains its title layers and the header and border hide for reuse.
- Options is a native form. Panel and Tracked Quests shortcuts open their respective categories.
  Enabled, width and title colors persist. Repeated values are ignored.

## Repeatable checks

Run `lua5.1 .tools/tests.lua` for correctness and `lua5.1 tests/benchmark.lua`
for optional host measurements. Tests cover both saved Enabled states, delayed
startup, pooled rows, newer owners, native measurement order, settings,
combat deferral, Edit Mode alignment and restoration. Strict mocks reject
unexpected focus, binding, menu and navigation access. An isolated build
with border cleanup deliberately removed failed the disable test.

| Host workload | 0.2.14 median / p95 (µs) | 0.2.15 median / p95 (µs) |
| --- | --- | --- |
| Unchanged layout, 12 rows | 1 / 2 | 1 / 2 |
| 12 native title writes and layout | 4 / 5 | 4 / 5 |
| Eight consecutive 12-title cycles | 34 / 35 | 34 / 35 |
| Disabled after activation, 12 writes | 1 / 1 | 1 / 1 |

Same Lua 5.1-compatible host with JIT disabled, identical mock workload,
50 warmups then 21 batches of 1,000 cycles. Percentiles describe batch means.
Empty loop cost was below timer resolution. No overhead was subtracted.
Heap growth with collection paused for 100 warm cycles rounded to 0.000 KiB
per cycle. This does not measure client rendering, cold allocations, actual
frame time or input latency. The extra title cache trial saved about 5 µs
per burst but added invalidation state and was discarded.

## Evidence still needed

Player feedback supports the visual design, width slider and Edit Mode alignment.
Screenshots show the native menu taking focus. Full controller A/Back sequences,
focus handoff to Options and bags, combat, untracking, live taint, mixed objective
types, and client CPU, frame and allocation comparisons remain unverified.
Measure idle, hidden, normal and burst activity against fresh native sessions.

The candidate ZIP passed the five-file inventory, checksum, isolated extraction
and update checks. No clean client launch was performed. Hosted CI, remote
publication setup and final artifact verification remain separate release gates.
