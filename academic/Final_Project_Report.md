---
title: "BookVerse – Smart Online Bookstore"
subtitle: "Final eProject Report"
date: "15 December 2026"
---

| | |
|---|---|
| **Student name** | ______________________ |
| **Enrollment no.** | ______________________ |
| **Batch / Group** | ______________________ |
| **Centre** | ______________________ |
| **Live system** | https://bookverse-1214-13658.web.app |

# 1. Introduction
**BookVerse** is a smart online bookstore for Android and the web.

- **Formats:** every book can be bought as a printed **hard copy** delivered across Pakistan, or as an instant **PDF that always costs exactly 50%** of the hard copy.
- **Catalogue:** 982 real, complete books, organised into 25 animated section cards for fields, story genres and famous authors.
- **Platform:** the system is built with **Flutter** and **Google Firebase** (Blaze plan) and is deployed live.

# 2. Requirements
## 2.1 Functional requirements
1. **Accounts:** registration with email verification, sign-in, Google sign-in, password reset, "remember me", sign out of all devices, and account deletion.
2. **Catalogue:**
   - browsing by section cards (fields, stories, authors) and section pages with search and sorting;
   - global fuzzy search, voice search and ISBN barcode scanning.
3. **Book details:** hard-copy or PDF choice, genuine discounts, free sample, reviews, AI summary and similar books.
4. **Cart:** quantities, format switching, save for later, coupons and server-calculated totals.
5. **Checkout:** addresses, COD for hard-copy-only carts, JazzCash, Easypaisa and card (sandbox), signed payment verification, and order numbers `BV-YYYY-NNNNNN`.
6. **Orders:** live status tracking, cancellation, refunds, reorder and invoice.
7. **Library:** a secure watermarked 3D page-turn reader with bookmarks, highlights, search, night/sepia modes, PDF download and reading progress.
8. **Engagement:** wishlist with price-drop and back-in-stock alerts, loyalty points, achievements, reading goals and notifications.
9. **Assistant:** an AI assistant that recommends only real catalogue books.
10. **Emails:** transactional emails, with a PDF payment slip on order and payment confirmation.
11. **Admin:** dashboard, books, orders, refunds, PDF access, customers and roles, coupons, banners, flash sales, reviews, emails, push, settings, audit log and CSV export.

## 2.2 Non-functional requirements
- **Security:** no secrets in the app, server-side rules and verification, private PDFs.
- **Performance:** offline cache, fast per-section queries, 60 fps GPU animations.
- **Accessibility:** a reduce-motion mode, semantic labels, dark and light themes.
- **Reliability:** transactions, idempotent orders and emails, retries with backoff.

# 3. System design
## 3.1 Architecture
![System architecture](../docs/diagrams/architecture.png)

## 3.2 Data model (Firestore)
![Entity relationship diagram](../docs/diagrams/er_diagram.png)

## 3.3 Data flow
![Data flow diagram](../docs/diagrams/dfd.png)

## 3.4 Use cases
![Use case diagram](../docs/diagrams/use_case.png)

# 4. Implementation
## 4.1 Front end (Flutter)
The app uses feature-first Clean Architecture with Riverpod 3 for state, GoRouter 17 for navigation and `Decimal` for money.

The 3D motion system:
- `Tilt3D`: pointer- and touch-following perspective tilt with a light sheen.
- `Entrance3D`: staggered flip-in for list and grid items.
- `Perspective3DTransitionsBuilder`: 3D page transitions on every platform.
- `AuroraBackground`: an animated background painted once behind the app.

## 4.2 Back end (Cloud Functions)
There are 35 TypeScript functions in `asia-south1`:
- commerce (quote, order, payment, webhook, cancel, refund, reorder);
- library (secure PDF access and streaming, reading stats);
- account, AI assistant and admin;
- triggers (email, push, price alerts, reviews) and the hourly scheduler.

## 4.3 Pricing rules
```
pdf_selling  = hard_selling  / 2
pdf_original = hard_original / 2
discount %   = (original − selling) / original × 100
Mandatory test: 15,000 / 3,000 → PDF 7,500 / 1,500 → 80 % → saves 12,000 / 6,000
```

## 4.4 Real catalogue
- **Selection:** a Python pipeline (`tools/select_sections.py`, `tools/build_catalog_v2.py`) picks 50 books per section from Project Gutenberg and adds open-licence textbooks (OpenStax, GoalKicker, Kuphaldt).
- **Processing:** it typesets the plain texts into A5 PDFs with chapter outlines, cuts free samples and extracts real covers.
- **Upload:** files are uploaded to Storage (2.2 GB) and the books are written to Firestore.
- **Licences:** see `docs/BOOK_SOURCES_AND_LICENSES.md`.

# 5. Screens
![Home – fields](../docs/screenshots/01_home_fields.jpg)

![Home – stories](../docs/screenshots/02_home_stories.jpg)

![Home – famous authors](../docs/screenshots/03_home_authors.jpg)

![3D tilt on hover](../docs/screenshots/04_3d_tilt.jpg)

![Section page – Programming](../docs/screenshots/05_section_programming.jpg)

![Book details – hard copy vs PDF](../docs/screenshots/08_book_details_formats.jpg)

![Cart](../docs/screenshots/09_cart.jpg)

![Checkout – payment methods](../docs/screenshots/10_checkout_payment.jpg)

![My Library](../docs/screenshots/11_library.jpg)

![Secure reader with watermark](../docs/screenshots/12_reader_watermark.jpg)

![Payment methods (sandbox)](../docs/screenshots/15_payment_methods.jpg)

![JazzCash waiting screen – real-time status, countdown, Check Payment Status](../docs/screenshots/16_payment_waiting_jazzcash.jpg)

![Clearly labelled sandbox wallet simulator](../docs/screenshots/17_sandbox_simulator.jpg)

![Payment verified – success animation](../docs/screenshots/18_payment_success.jpg)

![Payment slip PDF (email attachment)](../docs/screenshots/14_payment_slip-1.png)

# 6. Payment gateway integration
- **Methods:** Credit Card, Debit Card, JazzCash, Easypaisa, Bank Transfer, other mobile wallets, Cash on Delivery (hard copies only) and Sandbox. All amounts are in PKR.
- **Cards:**
  - Validation on the device: the Luhn (mod-10) check, network detection with length rules, MM/YY expiry and a 3- or 4-digit CVV.
  - An interactive 3D card that flips when the CVV field is focused and shows only the last 4 digits.
  - Card details are tokenised on the device; the CVV and full number are never stored or sent.
  - A valid Luhn check is never treated as an authorisation.
- **Wallets:**
  - The customer enters a Pakistani mobile number, which is validated and stored only masked.
  - The server creates the attempt reference `BVP-YYYYMMDD-XXXXXXXX` with an expiry time, and the customer approves the payment in the official app.
  - The gateway sends an HMAC-signed notification. The server verifies the merchant, reference, amount, currency, signature and duplicates, then **confirms with the gateway status inquiry** before fulfilling.
- **Real-time waiting screen:** a Firestore listener drives the status, with a countdown, **Check Payment Status** (rate-limited, never a new charge), cancel and retry. A success check with confetti or a failure animation shows the result.
- **Statuses:** pending, awaiting approval, processing, verifying, paid, failed, cancelled, expired, refunded, partially refunded, requires reconciliation.
- **Background job:** a 5-minute job expires attempts, releases unpaid stock reservations and catches late payments.
- **Admin Payment Management:**
  - Revenue KPIs and method analytics charts; transaction search and filters; Excel (.xlsx) and PDF export.
  - Re-check with the gateway, and full or partial refunds (a full refund revokes PDF access).
  - A reconciliation queue and a payment audit log.
  - Admins cannot mark online payments as paid.
- **Modes:**
  - **Sandbox** (current): a simulated gateway and a clearly labelled simulator.
  - **Production:** JazzCash, Easypaisa and card adapters, plus Secret Manager credentials; see `docs/PAYMENT_GATEWAY_SETUP.md`.
  - Live provider integration requires genuine merchant accounts and has not been tested.

# 7. Security
| Threat | Mitigation |
|---|---|
| Client changes prices, stock or payment status | All money operations run in Cloud Functions; rules make orders, payments and purchases read-only |
| Fake "paid" event | HMAC-SHA256 signature verified with a timing-safe comparison |
| PDF piracy by URL sharing | Private bucket folder, 5-minute tokens, ownership check, watermark |
| Privilege escalation | Roles changeable only by `adminSetRole` (super_admin); every admin function re-checks |
| Leaked secrets | SMTP and HMAC secrets in Secret Manager; Gemini via the service account |
| Duplicate orders or emails | Idempotency keys and dedupe document ids |

# 8. Testing
| Suite | Result |
|---|---|
| `flutter analyze` | 0 issues |
| Flutter unit and widget tests (including the card validation suite) | 57 / 57 passed |
| Cloud Functions unit tests | 23 / 23 passed (including the mandatory pricing test and payment core) |
| Payment integration tests (Firestore emulator) | 18 / 18 passed |
| Manual end-to-end on the live system | 20 cases (see `docs/TEST_CASES_AND_RESULTS.md`), including real sandbox orders BV-2026-001001/001002/001004 (JazzCash via Check Payment Status) and email delivery with payment slips |

# 9. Conclusion and future work
BookVerse meets the specification: dual-format purchasing with an exact 50% PDF price, genuine discounts, secure delivery, emails with payment slips, an honest AI assistant, a complete admin dashboard, and a polished 3D animated interface on a real catalogue of 982 books.

**Future work:**
- Live JazzCash/Easypaisa merchant integration.
- A courier tracking API.
- An iOS build.
- Personalised recommendations from reading history.

# Appendix A – Demo accounts
| Role | Email | Password |
|---|---|---|
| Customer | customer@demo.bookverse.pk | Demo@Reader2026 |
| Administrator (only one) | bookverse.co.pk@gmail.com | set by the owner – not printed |

# Appendix B – Submission contents
| Item | Contents |
|---|---|
| `BookVerse.apk` | Android app |
| `source_code/` | Flutter app, Cloud Functions, rules, tools, tests |
| `database/firestore_backup.json` | Database backup (catalogue, sections, coupons, settings), plus rules and indexes |
| `docs/` | Technical documentation, manuals, diagrams, screenshots |
| `academic/` | Proposal, this report, status reports, feedback form, presentation, viva Q&A, demo script |
