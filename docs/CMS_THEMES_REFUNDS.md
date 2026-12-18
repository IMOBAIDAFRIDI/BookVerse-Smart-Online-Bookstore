# BookVerse – CMS, 10 Themes, Refunds & Interactive Cards

This upgrade keeps every existing feature (catalogue, cart, checkout, sandbox payment gateway, PDF access control, admin
console) and adds a database-driven configuration system on top of it.

## 1. What was added

| Area | Where | Notes |
|---|---|---|
| Premium launch splash (default exactly 5 s) | `lib/features/splash/presentation/splash_screen.dart` (`LaunchSplash`) | Opening book, floating pages, glowing particles, logo zoom, tagline typing, fade-out. Shown over the first page on every launch (deep links still work). Duration/style/logo from the CMS. |
| Interactive book cards | `lib/features/catalog/presentation/book_card.dart` | Front: cover + title (+ discount badge, wishlist). Click → the card lifts, flips in 3D and grows over the grid (layout never moves) to show description, author, category, pages, language, year, rating & latest review, hard copy + PDF price, Add to cart, Buy now, wishlist. Click outside / flip icon / Esc → back. |
| Refund & Return Policy | `/refund-policy`, footer, profile, checkout notice, refund form | Text generated from the live percentages (10 % PDF, 25 % hard copy, editable). |
| Refund management | `firebase/functions/src/refunds.ts`, `lib/features/refunds/…`, `Admin → Refunds` | Item selection, reasons, evidence upload, automatic calculation (server-side), approve / reject / waive deduction, return-received step for hard copies, gateway refund (sandbox) or manual record (COD), PDF access removed, notifications, history. |
| Central config (CMS) | `siteConfig/live`, `siteConfig/draft`, `siteConfigHistory` | Draft → Preview → Publish → Rollback. |
| Admin CMS | `Admin → Site content (CMS)` | Branding (name, logo, favicon, splash), home sections order/visibility (drag & drop), animation speed, footer, static pages, FAQs, contact & social, feature toggles, maintenance mode, SEO, versions. |
| 10 themes | `lib/core/theme/themes.dart`, `home_layouts.dart`, `theme_background.dart`, `app_shell.dart` | Each theme has its own navigation, home page layout, card design, product-page header, background, fonts, radius and animation speed. |
| Theme Manager | `Admin → Themes` | Live thumbnails, device previews (desktop/tablet/mobile), activate for website/app/both, customise colours/fonts/radius/speed, reset, restore previous, schedule changes. |
| Complaints | `/support`, `Admin → Complaints` | Customer form, admin status + reply, notification. |
| Users | `Admin → Customers` switch | `adminSetUserActive` disables the Firebase Auth account (real block) and revokes sessions. |
| Analytics | `Admin → Dashboard` | 7 d / 30 d / 90 d / 1 y, weekly & yearly revenue, payment success/pending/failed, refund statistics, most viewed books, exports (Excel/CSV + PDF). |

## 2. The 10 themes

| # | Id | Navigation | Home layout | Cards / details |
|---|---|---|---|---|
| 01 | `minimal` | Clean top bar | Whitespace list of sections | Flat bordered covers |
| 02 | `luxury` | Centered masthead, gold underline | Cinematic hero + gold-framed portraits | Gold frame, blurred backdrop |
| 03 | `glass` | Floating frosted pill | Floating glass cards over gradient mesh | Frosted glass back |
| 04 | `vintage` | Masthead | Wooden bookshelves with standing books | Paper frame + spine shadow |
| 05 | `cyberpunk` | Neon side rail | Numbered neon data tiles, glitch title | Neon glow borders |
| 06 | `pastel` | Floating pill | Bouncy pastel bubbles | Rounded pastel shadows |
| 07 | `ecommerce` | Two-row marketplace header + search | Promo slider, filter chips, dense product grid | Marketplace tiles |
| 08 | `cinematic` | Transparent overlay bar | Full-width featured banner + horizontal rows | Poster tiles, backdrop |
| 09 | `aurora` (default) | Top bar / floating bar | 3D section cards (signature BookVerse) | 3D books |
| 10 | `editorial` | Masthead | Magazine cover story + numbered columns | Editorial rules, flat cover |

Themes change live for every visitor through Firestore — no rebuild, reinstall or redeploy. Admins can test any theme
in a single tab with `?previewTheme=<id>` (used by the device previews).

## 3. Database migration (Firestore)

No existing data has to change. New collections / documents:

```
siteConfig/live            public read; written only by adminPublishConfig / adminRollbackConfig
siteConfig/draft           admins read/write
siteConfigHistory/{id}     admins read; previous live versions (rollback)
refundRequests/{id}        new fields: items[], reason, details, evidence[], paid_amount, deduction_amount,
                           refund_amount, policy, history[], status pending|awaiting_return|refunded|rejected
orders.order_items[].refund_status   requested | awaiting_return | refunded | rejected
complaints/{id}            customer create (own), admin update
Storage refundEvidence/{uid}/…   customer upload (images/PDF ≤ 8 MB), admin read
Storage cms/…              public read, admin upload (logo, favicon)
```

Deploy:

```
firebase deploy --only firestore:rules,storage
firebase deploy --only functions:requestRefund,functions:quoteRefundRequest,functions:adminResolveRefund,\
functions:adminPublishConfig,functions:adminRollbackConfig,functions:adminSetUserActive,\
functions:adminRespondComplaint,functions:adminDashboard
flutter build web --release --no-wasm-dry-run && sh tools/cache_bust_web.sh && firebase deploy --only hosting
```

The first publish creates `siteConfig/live`; until then the app uses built-in defaults (5-second splash, theme 09,
10 % / 25 % deductions, default pages and FAQs).

## 4. Security

* Refund amounts, eligibility and deductions are computed only in Cloud Functions; the app's numbers are a preview.
* Only `adminPublishConfig` / `adminRollbackConfig` (admin role re-checked) can change the live configuration; every
  publish and rollback is written to `auditLogs`.
* SMTP and payment credentials stay in Secret Manager — the CMS links to their status pages but never shows or edits them.
* Online refunds go through the payment gateway's refund API (sandbox); an administrator cannot mark money as refunded
  without the gateway confirming it. COD refunds are recorded as manual.
* Mandatory consumer rights: the administrator can waive the deduction (shop at fault, legal requirement).

## 5. Tests

* `firebase/functions/src/test/refundPolicy.test.ts` – spec examples (1,500 → 1,350; 3,000 → 2,250), coupon spreading,
  delivery exclusion, waiver, clamping, eligibility windows.
* `test/unit/refund_math_test.dart` – the app-side mirror of the same calculation.
* Live checks: splash, refund policy, refund form calculation, flip cards, all 10 themes (desktop + 390 px mobile),
  Theme Manager activate / restore / device preview, CMS, dashboard analytics.

## 6. Platform notes

* Theme, branding, pages, features and maintenance mode update the installed Android app live as well.
* The Android launcher icon and app name on the phone's home screen are part of the APK and need a new build to change.

## 7. 3D space experience (added later)

* Instant HTML/CSS splash in `web/index.html` (warp-speed star tunnel, 3D book, sparks, 3D letters) – visible from the
  first paint, exactly the CMS duration (default 5 s); the app loads underneath.
* `lib/core/animations/ambient_3d.dart` – real-time 3D scene behind every page: GPU nebula shader
  (`shaders/nebula.frag`), warp star field and lit, depth-sorted 3D book meshes; the camera follows the pointer.
* `lib/core/animations/game_fx.dart` – tap shock-waves, cursor comet trail, scroll tilt; `celebrate.dart` – fireworks
  on add-to-cart and successful payment; 3D door page transitions and 3D cube tab switching.
* `lib/features/home/presentation/space_home.dart` – three home explorers the admin chooses in
  **Admin → Themes → 3D Space home**: Galaxy Ring (3D carousel), Planet System (sections orbit planets) and Warp
  Corridor (fly through a tunnel), shown on the 3D theme only or on every theme (`siteConfig.design.space_home`,
  `space_scope`). Preview any mode with `?spaceHome=galaxy|planets|warp`.
* Admin → CMS → Features → "3D ambient background" switches the background scene off for slow devices.

## Website address (Admin → Website address)

* **Title and address are separate.** The title (Branding name) is saved with "Save & publish title"; the address is changed in its own card.
* **Two kinds of address:** a free `<name>.web.app` address, or your own domain (e.g. `kitabghar.example.com`).
* **Server side only** (`firebase/functions/src/domains.ts`): every call checks the administrator role, validates the name (`normaliseAddress`, unit-tested) and checks availability with Firebase Hosting's `validateOnly` API before anything is created. Every step is written to the audit log.
* **Flow:** Check availability → preview *current → new* → type the new address to confirm → Start. For a custom domain Hosting returns the exact DNS records (A / TXT / CNAME, add or remove) which are shown with copy buttons, plus the host, ownership and certificate status; the page re-checks every 45 s.
* **Activation** is only possible once Hosting reports the domain active **and** the server itself loads the store over HTTPS. Until then the current address keeps working.
* **After activation:** the old `.web.app` site becomes a path-preserving 301 redirect (custom domains on the same site are forwarded by `web/index.html`); e-mails, payment confirmation links and share/reset links use the new address (`primaryUrl()` / `Env.liveUrl`); PDF downloads are served by Cloud Functions and are unaffected; the new host is added to Firebase Auth's authorised domains so Google sign-in keeps working.
* **Deploying later:** use `tools/deploy_web.sh` – it deploys to whichever Hosting site currently serves the store.
* **Requirement:** the Cloud Functions service account needs the *Firebase Hosting Admin* role (granted by default via the project's Editor role).

## Universe World game (robot_world.dart + functions/src/world.ts)
* Robot moods (happy after adding to cart / finding a star, sad when a command fails, sleeping with Zzz after 20 s idle), Space = jump, Space twice = jet-pack hover, cart books orbit the robot.
* Performance: the first 4 s are measured; under 40 FPS "Lite effects" (fewer stars, no nebula/particles) and the 30 FPS battery saver switch on. Both can be changed in the game menu (G).
* Camera modes (C / camera chip): chase, overhead, cinematic orbit; Q/E turn the camera. Day/night sky, auto aurora at night, meteor showers, admin "golden sale sky". Falling-star "discount meteors" over books with 20 %+ off.
* AI guide: "koi kitab batao…" asks the existing `assistant` function and walks to the suggested book. "My Library" planet with purchased PDFs. Robot colours unlock with lifetime points.
* Server: `worldEvent` (daily, section, treasure, check = real paid order / 5 wishlist items), daily cap, `redeemPoints` creates a single-use coupon bound to the user (`user_id` checked in `buildQuote`), `leaderboard` (first names, opt-out), `worldSetLeaderboard`, `adminResetPlayer`. Hidden stars change daily (`treasuresFor`).
* Multiplayer: `worldPresence/{uid}` – own doc only, fixed fields validated by rules (position, colour, emoji 0–6, sanitised first name), **no free text / no chat**; stale docs removed hourly.
* Admin → 3D Space, Nav & Footer → "Universe World – game settings": event, quests, leaderboard, multiplayer, rewards (clamped server-side).
