# Orchestrator ledger: cheesy-scribe (+ TKForgeWorks_website)

Last updated: 2026-12-07 by the 1.0 session. CHEESE-52 (with org TKFW-118) reviewed; forge-core FC-14/FC-15 and forge-ui FU-7 merged (their logs are in those repos).
Tracker mode: off

## Active

| ID | Chunk | Tier / agent | Model | Status | Dispatched | Done-check | Ticket |
|---|---|---|---|---|---|---|---|

## Done (this session)

| ID | Chunk | Tier | Verdict | Reworks | Result |
|---|---|---|---|---|---|
| T-008 | CHEESE-87 live pending count | T3 herdr codex (warm context on the same files) | accepted | 0 (main thread fixed a regression it flagged) | Service keeps pending = dirty + tombstones live; row shows the count outside syncing. Its 'noticed' item was real: count-only emissions re-armed the error backoff; main thread made the coordinator react to phase changes only, with a test that fails without it. Full suite 221 green on 3.47.5. Commit f707382. |
| T-006 | CHEESE-88 offline timeout | T3 herdr codex (default, not evaluated) | accepted | 2 | Delta 1 (stale-run writes, which the worker caught itself), delta 2 (per-call 20 s timeout instead of per-attempt, so a slow first sync can finish). Offline = no auto-retry, no edit-debounce. Commit 39df693. |
| T-007 | CHEESE-85 store screenshots | T3 herdr codex (default, not evaluated) | accepted | 0 | 7 PNGs 1080x1920 RGB via golden_screenshot in tool/screenshots; main thread declared `image` as a dev dep; regen byte-identical. PR #86 merged dc71f49. |
| T-005 | CHEESE-72 FeedbackFab on 8 screens + Home coexistence + tests | T3 opus | accepted | 0 | FeedbackFab (small, bordered surface, own hero tag), 9 placements incl. About via Stack overlay, Home Column inside the slide/fade pair with padding 136, 4 tests. Main thread then raised the other screens' bottom padding 32 → 72 (agent's own 'noticed' item). Full suite + renders by the main thread. |
| T-004 | CHEESE-72 source in form + payload | T2 sonnet | accepted | 0 | `screen` in toJson, fourth plain-text line on the attached card, three test changes + two new tests; sensible deviation (push from /stats since a successful send pops). Full suite + renders run by the main thread after T-005. |
| T-001 | CHEESE-71 Share row in Settings | T2 sonnet | accepted | 0 | share_plus 13.3.1, share_app.dart, row at top of ABOUT, pumpApp(share:), 1 test. Main thread: format + analyze clean, 193/193 tests, renders 162/168 identical with the 6 Settings scenes the only change. Uncommitted on v0.4.0/CHEESE-71-share-row. |
| T-002 | TKFW-88 share page /apps/cheesy-scribe/ | T3 opus | accepted | 1 delta (Tim's decisions, not a defect) | Page, client chooser, sitemap, OG tags, then the delta: project page content/projects/cheesy-scribe.md, build-time icon fetch (scripts/fetch-app-icons.mjs as prebuild, gitignored output, README), icon beside the h1, unconditional project link. Main thread rebuilt from a clean icon state: lint/typecheck/build clean, fetch line printed, project page and link present. Uncommitted in the main website checkout. |
| T-003 | TKFW-89 relay `screen` field | T1 haiku | accepted | 0 | Diff matches the brief line for line; lint + typecheck re-run clean by the main thread. Uncommitted in the website-89 worktree. |
| T-101 | CHEESE-52 + org TKFW-118: PLAY_STABLE_TRACK + promote.yml | T3 herdr claude (Opus 5.5, cwd ~/projects/.github, --add-dir cheesy-scribe) | accepted | 0 | release.yml track expression checked for RC / stable set / stable unset; promote.yml caller; actionlint clean; brief copied to briefs/CHEESE-52.md, report in the org repo's reports/TKFW-118.md |

## Notes

- Branches: cheesy-scribe `v0.4.0/CHEESE-71-share-row`; website `feature/TKFW-88-cheesy-scribe-share-page` (main checkout) and `feature/TKFW-89-feedback-screen-field` (worktree in the session scratchpad). All pushed empty.
- Cross-repo contract fixed by the main thread: relay field `screen`, optional string 1..60, email line "Screen:" after Device; share URL `https://tkforgeworks.com/apps/cheesy-scribe/`.
- CHEESE-72 follow-up (inline, main thread): About's Stack overlay was the agent's workaround for a missing slot; opened forge-ui FU-8, shipped `v0.2.1-rc.1` (forge-ui PR #22) and re-pinned here, so About now uses `ForgeAboutScreen.floatingActionButton`. Renders: 164/168 identical to the first CHEESE-72 pass; the 4 scrolled About scenes change on purpose (footnote clears the button).
