# BookVerse – Smart Online Bookstore

> *Every Book Opens a New World.*

BookVerse is a Flutter bookstore for **Android and the web**. It runs on **Google Firebase** (Blaze plan). Every book can be bought as a **printed hard copy** delivered across Pakistan, or as a **PDF that always costs exactly 50% of the hard copy**.

| | |
|---|---|
| **Live web app** | https://bookverse-books.web.app |
| **Android app** | `BookVerse.apk` (in the submission folder) |
| **Catalogue** | 982 real, complete books in 25 sections (fields, story genres and famous authors) |
| **Backend** | Firebase Auth, Cloud Firestore, Cloud Functions (Node 22, asia-south1), Cloud Storage, Hosting, FCM, Vertex AI Gemini |
| **Setup for end users** | None. The Firebase configuration is compiled into the app, so users never type a URL or key. |

## Highlights
- **Dual-format purchasing.** Hard copy or PDF, with the PDF price derived on the server as exactly half of the hard copy. Genuine discounts are shown with the original price struck through. Prices are clearly labelled demo prices.
- **Real books.** Every PDF is a complete book. Sources are listed in [docs/BOOK_SOURCES_AND_LICENSES.md](docs/BOOK_SOURCES_AND_LICENSES.md):
  - Project Gutenberg (public domain)
  - OpenStax
  - GoalKicker *Notes for Professionals*
  - Tony R. Kuphaldt's *Lessons in Electric Circuits* and electronics modules
  - David J. Eck
  - Marijn Haverbeke
- **Section-based home page.**
  - Cards for each field (Programming, Electrical Engineering…), each story genre (Horror, Mystery & Suspense…) and each famous author (William Shakespeare, Christopher Marlowe, Charles Dickens…).
  - Every card shows three real covers in a 3D fan.
  - Tapping a card opens a section page with search and sorting.
- **Fully animated, 3D interface.**
  - 3D page transitions, a perspective tilt with light sheen on cards, and staggered 3D flip-in lists.
  - An animated aurora background, a 3D book on the details page and a page-turn reader.
  - All animations honour the OS "reduce motion" setting.
- **Secure PDFs.**
  - Paid files sit in a private Storage folder with no client access.
  - The `pdfAccess` function checks ownership and issues a 5-minute link.
  - Files are watermarked in the reader and downloadable as `Book title.pdf`.
- **Payments (sandbox gateway, production-ready architecture).** See [docs/PAYMENT_GATEWAY_SETUP.md](docs/PAYMENT_GATEWAY_SETUP.md).
  - Methods: Credit and Debit Card, JazzCash, Easypaisa, Bank Transfer, other wallets, COD (hard copies only) and Sandbox, all in PKR.
  - Cards: Luhn, expiry and CVV validation, an interactive 3D flip card, and tokens created on the device.
  - Wallets: approval in the official app. Signed webhooks are confirmed by a gateway status inquiry.
  - A real-time waiting screen with countdown, **Check Payment Status**, cancel and retry. Refunds and reconciliation are handled server-side.
  - Admin Payment Management: KPIs, charts, Excel/PDF reports and an audit log.
  - Live provider integration needs genuine merchant credentials.
- **Emails.** Gmail SMTP from Cloud Functions with branded templates. Order and payment confirmations carry the **payment slip as a PDF attachment**.
- **AI assistant.** Gemini on Vertex AI recommends only books that exist in the catalogue, and falls back to catalogue search if the AI is unavailable.
- **Admin dashboard.**
  - Live stats and charts.
  - Management of books, orders, refunds, PDF access, coupons, banners, flash sales, reviews, customers and roles.
  - Email logs, push notifications and CSV export.

## Repository layout
```
lib/                    Flutter app (feature-first clean architecture, Riverpod, GoRouter)
firebase/functions/     Cloud Functions (TypeScript) + unit tests
firebase/*.rules        Firestore & Storage security rules, indexes
tools/                  Catalogue builder, seeders, demo-account creator
database/               Firestore backup (JSON) of the demo data
docs/                   Technical documentation, manuals, diagrams
academic/               Proposal, report, status reports, presentation, viva Q&A
test/                   Flutter unit & widget tests
```

## Quick start (developers)
```bash
flutter pub get
flutter run -d chrome            # web
flutter build apk --release --target-platform android-arm,android-arm64      # Android phones
cd firebase/functions && npm ci && npm test
```
For a full walkthrough, including deploying your own Firebase project, see [docs/INSTALLATION_GUIDE.md](docs/INSTALLATION_GUIDE.md).

## Demo accounts
See [docs/DEMO_ACCOUNTS.md](docs/DEMO_ACCOUNTS.md). These are demo-only credentials.

## Documentation
- [Installation guide](docs/INSTALLATION_GUIDE.md)
- [Firebase configuration](docs/FIREBASE_CONFIGURATION.md)
- [Email configuration](docs/EMAIL_CONFIGURATION.md)
- [AI integration](docs/AI_INTEGRATION.md)
- [API (Cloud Functions) reference](docs/API_DOCUMENTATION.md)
- [User manual](docs/USER_MANUAL.md)
- [Admin manual](docs/ADMIN_MANUAL.md)
- [Developer guide](docs/DEVELOPER_GUIDE.md)
- [Test cases & results](docs/TEST_CASES_AND_RESULTS.md)
- [Book sources & licences](docs/BOOK_SOURCES_AND_LICENSES.md)
- Diagrams: `docs/diagrams/` (architecture, ER, DFD, use case)
