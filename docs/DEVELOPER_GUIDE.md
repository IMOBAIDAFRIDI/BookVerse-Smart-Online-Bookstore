# Developer guide

## Generated files
- `lib/core/theme/fonts.dart`: run `python3 tools/make_fonts.py` after adding a font to `fontChoices`. Do not import `google_fonts.dart` directly, it adds about 8 MB to the web app.
- `web/universe/models/people/anim_*.json`: made from the Rocketbox FBX animations with `tools/make_people_clips.mjs`.
- Deploy the website with `sh tools/release_web.sh` after `flutter build web --release`.

## Architecture
- **Flutter app:** feature-first Clean Architecture. Each feature has `data/` (repositories that talk to Firebase), `domain/` (models) and `presentation/` (screens and widgets).
- **State:** Riverpod 3 (Notifier, AsyncNotifier, FutureProvider.family, StreamProvider).
- **Navigation:** GoRouter 17 with a `StatefulShellRoute` for the bottom navigation and an auth-aware redirect. A user counts as signed in only after verifying their email.
- **Money:** `Decimal` on the client (`core/pricing/pricing.dart`) and integer paisa on the server (`functions/src/lib/pricing.ts`). Both use the same formulas, and the server quote is authoritative.

```
lib/
  core/       theme, pricing, errors (AppException), router, services (firebase_providers, push),
              widgets, animations (Motion, Tilt3D, Entrance3D, Perspective3DTransitionsBuilder, AuroraBackground)
  features/   splash, onboarding, auth, home, catalog, search, cart, checkout, orders,
              library (reader, PDF download), wishlist, profile, assistant, admin, shell
firebase/functions/src/
  lib/        core (auth/roles helpers), pricing, email (+ templates), receipt (payment slip PDF), constraints
  commerce.ts library.ts auth.ts admin.ts triggers.ts assistant.ts index.ts
```

## Key rules enforced in code
1. **PDF price = hard price ÷ 2.** Derived in `derivePrices()` (server) and `BookPricing` (client), and guarded by a Security Rule on admin edits.
2. **Unverified original prices show no discount.** `price_status = 'unverified'` hides the strikethrough and badge.
3. **COD only when the cart has no PDFs.**
4. **PDFs unlock only after a signature-verified payment event,** through `handleGatewayEvent`.
5. **No secret in the app.** SMTP, Resend and the payment HMAC secret live in Secret Manager; Gemini uses the service account.

## Animation system (`core/animations/motion.dart`)
- `Motion.reduced(context)` turns every animation off when the OS requests reduced motion.
- `Tilt3D` gives a perspective tilt that follows the pointer or finger, with a radial sheen, using transforms only (GPU) inside a `RepaintBoundary`.
- `Entrance3D` is a staggered flip-in for grid and list items.
- `Perspective3DTransitionsBuilder` is registered in `pageTransitionsTheme` for every platform.
- `AuroraBackground` draws drifting radial gradients once in `MaterialApp.builder`; scaffolds are transparent.

## Catalogue pipeline (`tools/`)
- `select_sections.py`:
  - chooses 50 books per section from the Project Gutenberg catalogue CSV, ranked by popularity and classic lists;
  - adds GoalKicker, OpenStax and Kuphaldt PDFs;
  - writes `catalog_plan.json`.
- `build_catalog_v2.py`:
  - downloads each book and typesets Gutenberg texts into A5 PDFs with reportlab (chapter outline, page numbers, DejaVu fonts);
  - cuts samples with pypdf and takes covers (Gutenberg cover or `pdftoppm` page 1);
  - uploads to Storage and writes `books` and `categories`.
  - It is idempotent and cached.

## Testing
```bash
flutter analyze             # 0 issues
flutter test                # unit + widget tests
cd firebase/functions && npm test   # pricing & AI-constraint tests (node:test)
```

## Conventions
- Firestore fields use snake_case to match `Book.fromJson`.
- Callable errors use the `CODE: message` format.
- New user-visible features must respect `Motion.reduced`.
