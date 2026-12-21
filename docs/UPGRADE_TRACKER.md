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

## Phases 3–10 (2026-12-21)
| Phase | Delivered | Evidence | Not done / blocked |
|---|---|---|---|
| 3 Performance | 3D world quality levels Low/Medium/High/Ultra with auto-detection (FPS) and a saved choice; splash "Skip intro", 20 s retry box, short/no splash for returning visitors, 0.8 s with reduced motion | Skip button checked in headless Chrome | No Lighthouse/field measurement yet (needs the deployed build) |
| 4 Book card buying | Flipped card has an explicit format choice (hard copy / PDF), price, savings, stock, Add to cart, Buy now, wishlist, share, Read for Free; admin switch `design.card_purchase_controls` | build + analyze | – |
| 5 Read for Free | Server sessions (30 min, renew/end), one page at a time rendered by the server with pdf-lib, `no-store`, never the original file or a public URL; admin per-book switches (users / guests) | 5 unit tests + emulator E2E (paid book refused, page 42 = 1 page, page 51 = 400, ended session = 403) | EPUB reader not built |
| 6 Reading settings | 10 reading scenes behind the reader, room warmth, saved choice | build | Walkable 3D bookstores, avatars sitting/reading (IK) not built |
| 7 ML | Reproducible pipelines (intent classifier, recommender), model cards, metrics, Dart inference with parity test | pytest 4 pass, Dart parity test | **Neither model passed its gate**: intent macro-F1 0.12 vs keyword baseline 0.52; recommender NDCG@3 0.749 vs baseline 0.756 on *synthetic* data. Not used in the app. Facial-expression model **blocked**: no licensed dataset, camera stays off |
| 8 Librarian | Guided flow welcome → setting → book → open (reader / free reader / book page), on first 3D visit, HUD chip, Classic home buttons | build | Voice-only librarian conversation not added |
| 9 SEO / share links | `/book/<id>` and `/books/<slug>` server pages with title, description, canonical, Open Graph, JSON-LD Book+Product+Breadcrumb, then into the app; real 404; `sitemap.xml`; `robots.txt` – fixes bug #27 | 4 unit tests + hosting emulator: 200/200/404/sitemap | Needs production deploy to take effect |
| 10 Verification | analyze clean · Flutter 66 · functions 60 · ML 4 · web release + APK built | this run | – |

## Follow-up work (2026-12-21/22) – live on bookverse-books.web.app
| Area | Delivered | Evidence |
|---|---|---|
| Social | Reader profiles + avatar editor, friends, 1-to-1 chat (friends only), book clubs, block/report, admin moderation, social emails with opt-out | emulator E2E (non-members denied, direct writes denied), 66 server tests |
| EPUB | Private EPUB upload, same purchase/token checks as PDF, in-memory EPUB reader | analyze + build |
| Camera mood (custom model) | LAION EmoNet-Face Binary (CC BY 4.0, synthetic faces) → MediaPipe blendshapes → logistic model; test macro-F1 0.425 vs rules 0.281 (passed gate); runs only on device; admin switch, opt-in each time | ml/face/artifacts/metrics.json, Dart parity test, browser test: no external requests |
| Libraries | 10 walk-in libraries (first-person "real library" view, third-person own robot), librarian robot fetches books, pick-up → librarian counter → packing animation → sandbox checkout | screenshots, A* tests |
| Universe libraries | three.js real-time Orbital Station + Glass Dome (CC0 Poly Haven PBR textures, shadows, bloom), 360° panoramas rendered from the same scenes, rigged CC0 robots (librarian + every reader, live presence) | screenshots |
| Librarian journey | Welcome → environment step with animated previews (admin-enabled environments), camera / voice-mood / history suggestions, "Suggest another" → books by category, "Recommend something for me" (catalogue-grounded assistant) → cinematic entry → reader with ambient sound → reading menu (read myself, AI read aloud, explain in Urdu, summary, change environment, buy PDF / hard copy) | analyze, 73 Flutter tests |
| Admin | Community & reading page: social switches, moderation, library experience, view, environments, featured environment, sounds, camera mood, model status | – |
| Themes | 20 themes (10 new) | – |

## Still not done / limits
- `bookstore.com.pk` is not registered (DNS NXDOMAIN): it must be bought at PKNIC/registrar, then the DNS records from Admin → Website address added.
- Real payment gateway: sandbox only, by the owner's decision.
- Camera mood: 6 moods only; trained on synthetic faces; real-webcam accuracy not measured.
- Intent and recommender models did not pass their gates (not used).
- Robots are CC0 stylised robots with metallic materials, not photoreal humans (paid assets would need approval).
- Reading preferences are remembered per device, not yet synced to the account.

## Spec items not done (honest list)
10 new 3D bookstore worlds with navmesh; avatar editor; friends / chat / clubs; EPUB; new themes; transactional emails; further admin modules (only the switches above added); real payment gateway (sandbox only, as before).

## Deployment
Nothing from Phases 2–10 is on the live site. Production deploy (functions + rules + hosting) needs the owner's approval.
