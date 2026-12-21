# BookVerse • Aptech demonstration

## Baseline and preservation checklist

Reviewed source commit `84ae2b10d5d36002ada2b94bf41a51115dd927ac`. The independent backup branch is `backup/bookverse-before-aptech-20261221`. It is a code snapshot. The repository's demo JSON is not a backup of the live Firebase project. No changes to live records or merchant settings are planned.

Each row below is a release check. Mark a check complete only after running it on the candidate build.

| Area | Preserve and verify |
| --- | --- |
| Startup and identity | Branding, five-second configurable intro, onboarding, guest mode, email verification, Google, remember me, sign-out, password recovery, role checks |
| Catalogue | 982 records across 25 sections in the checked-in snapshot, demo price notices, covers, samples, full pages, share links, history, voice and barcode search, filters, card flip, wishlist and reviews |
| Shopping | Hard copy and PDF, cart, buy now, coupon scopes, save for later, stock, address, orders, invoices, cancellation, tracking, refunds and evidence |
| Sandbox | COD only for eligible print orders, test card validation, bank and wallet simulations, pending states, decline, retry, server verification, duplicate handling, receipts |
| Reader | Entitlement checks, private PDFs, sample mode, bookmarks, highlights, last page, night and sepia, search, download, progress and goals |
| Discovery | Gemini and offline fallback, grounded suggestions, voice control, category navigation and Classic view |
| World | Ten original themes, 16 space presets, mobile joystick, keyboard, camera settings, robot/human, jump, hover, teleport, presence, quests, leaderboards and coupons |
| Administration | 23 admin routes, roles, CMS, branding, themes, domains, reports, promotions, logs, moderation, support, inventory, payments and refunds |
| Services | Firestore and Storage rules, email queue, FCM, maintenance jobs, audit events, user privacy and offline fallbacks |

## Work sequence

1. Record baseline, backup, feature inventory and isolation of the demo branch.
2. Fix correctness and reliability issues before expanding the interface.
3. Improve theming, mobile navigation, home discovery, cards and accessibility.
4. Verify shopping and reading, then CMS, assistants and the virtual world.
5. Run regression checks, collect results and prepare a staging build. Production deployment needs separate approval.

## Demo boundaries

Keep provider payments in sandbox and use only synthetic test data. Never accept real card details in demo mode. Keep all merchant, mail and AI credentials out of the client and repository. Keep the main branch, live users and live Firestore untouched. Rehearse in an isolated project with the Firebase emulators or approved staging resources. Do not publish demo licences or prices as a commercial offer.
