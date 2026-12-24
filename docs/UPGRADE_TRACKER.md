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
| All 12 libraries on one engine (24 Dec) | The 10 bookstore libraries are now real-time three.js halls like the station and dome: 48 chairs, people, librarian steps, Computer Room, own look and environment (`web/universe/themes.js`). The old hand-drawn walk-in view was removed | every chair, shelf and librarian spot reachable in all 12; service steps run in all 12 |
| Every library its own building (24 Dec) | `web/universe/halls.js`: ten plans, roofs, bookcases, tables and chairs; `web/universe/pcrooms.js`: twelve Computer Rooms with their own layout, style and door position | every chair, shelf, librarian spot and computer reachable in all 12; service run in all 12 |
| Browser on the library computer (24 Dec) | `web/universe/pcweb.js`: tabs, search, favourites; foreign pages run in a sandboxed frame that cannot move or read BookVerse; Google search and maps inside, other sites as a browser window laid over the computer | address rules checked, 18 sites opened in the window, Google checked on a real computer |
| Library computer desktop (24 Dec) | Taskbar, Start menu, windows, disks, Explorer, Downloads, Pictures, Recycle Bin, Settings, Music (`pc.js`, `pcapps.js`, `pcicons.js`); own logo, icons and wallpapers | 17 browser checks + phone size |
| Library computer (24 Dec) | Books folder (982 samples) with a PDF window (pdf.js, `web/universe/pdf.js`), 8 games for children (`web/universe/games.js`) | desktop + phone browser tests |

## Still not done / limits
- `bookstore.com.pk` is not registered (DNS NXDOMAIN): it must be bought at PKNIC/registrar, then the DNS records from Admin → Website address added.
- Real payment gateway: sandbox only, by the owner's decision.
- Camera mood: 6 moods only; trained on synthetic faces; real-webcam accuracy not measured.
- Intent and recommender models did not pass their gates (not used).
- The 360° views are still pictures: the librarian there does not walk; the steps and the library computer work.
- Reading preferences are remembered per device, not yet synced to the account.

## Library update (2026-12-22/23) – live
| Area | Delivered | Evidence |
|---|---|---|
| People | Real human librarian, reader and visitors who read at the tables (Microsoft Rocketbox, MIT); admin chooses Humans or Robots | screenshots |
| Service at the chair | The librarian walks to the reader's chair, asks, fetches the book from the shelf, puts it on the table, and helps again after reading | real-mouse and keyboard-only browser tests |
| Controls | Arrow keys walk, Enter sits / opens / chooses, Esc skips or stands up, M opens the menu; joystick and action button on phones | 5 widget tests + browser tests (desktop and phone size) |
| Bigger halls | Station 42 × 34 m (was 26 × 20) with a gallery of books, dome 44 m across (was 30); 48 reading chairs in each (was 8), up to 8 reading visitors | path check to every chair and shelf in both halls |
| Computer Room | A separate room behind an automatic glass door, 18 computers that can be used (book search, encyclopedia, dictionary, notes, code lab, calculator) | browser tests on desktop and phone size; Wikipedia/Wiktionary tested with sample answers only |
| Navigation | No navigation bar inside the library, only Menu and Cart; the bar is unchanged in Classic view and on other pages | browser test |
| Loading | Library starts before the app; app code 13.9 → 5.1 MB, people animations 6.3 → 0.4 MB; intro at most 3 s, no "Skip intro" button needed | timings of the live site |

Checked: `flutter test` 78 passed · analyze clean. Joystick was tested at phone size in a browser, not on a physical phone.

## Deployment
Everything above is on https://bookverse-books.web.app. Earlier addresses redirect there.
