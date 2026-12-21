# BookVerse platform upgrade – tracker

Branch: `upgrade/phase-1-2` · Backup: git tag `backup-before-upgrade-2026-12-21` + `bookverse-before-upgrade-2026-12-21.tgz` (outside the repo).
Nothing on this branch is deployed to production until approved.

## Phase 1 – baseline (2026-12-21)
| Check | Result |
|---|---|
| `flutter analyze` | no issues |
| `flutter test` | 60 passed |
| functions `npm test` | 43 passed |

## Phase 2 – bugs (spec §26)
| # | Issue | Status | Evidence |
|---|---|---|---|
| 15 | Mixed-cart refund allocation | Fixed – per-line `coupon_share` saved on new orders; legacy orders re-allocated only over the coupon's format | TS + Dart regression: Othello hard copy refund = Rs 1,530 |
| 16 | Refund eligibility timestamps | Fixed – earliest `paid_at` (never `updated_at`); `delivered_at` never overwritten | code review |
| 9 | AI hard-copy budget | Fixed – `matchingFormats` per format | 4 tests |
| 13 | AI conversation history | Fixed – last 10 messages sent | code review |
| 14 | AI full catalogue reads | Fixed – 5-min instance cache + fresh `getAll` re-validation of returned IDs | code review |
| 10 | Search price filter by format | Fixed – `SearchEngine.budgetFormats`, "PDF fits budget" tag | 3 tests |
| 11 | Search capped at 60 | Fixed – all matches, lazy list/grid | test (150 results) |
| 17 | Disabled payment methods selectable | Fixed – `enabled_methods` in server quote, hidden in checkout, rejected by `placeOrder` | code review |
| 18 | Net revenue after partial refunds | Fixed – gross / refunded / net KPIs | build |
| 4, 5 | Classic mode not persistent | Fixed – one stored preference (home, navbar, category pages), admin default `design.default_mode` | manual |
| 3 | Cache cleared every visit | Fixed – only when the build version changes | code review |
| 20 | Guest profile "null" stats | Fixed – zeros | code review |
| 25 | Multiplayer presence / counts | Fixed – per-device docs, early start, clock-skew tolerance, visible errors; counter says "on this page" | Emulator E2E: two signed-in test users see each other |

After Phase 2: `flutter test` 65 passed · functions 51 passed · analyze clean.

## Not started yet (later phases)
Phases 3–10 of the spec: new themes/environments, librarian flow, avatar editor, social/chat, EPUB & free-reading sessions, SEO pages, admin modules, emails, performance measurement, and the three ML training pipelines (need licensed datasets – blocker to be documented).
