# Firebase configuration

| Service | Use |
|---|---|
| **Authentication** | Email/password with email-link verification and password reset; Google sign-in (popup on web, provider flow on Android). "Remember me" uses LOCAL or SESSION persistence. Sign-out-everywhere revokes refresh tokens. |
| **Cloud Firestore** (asia-south1) | All app data. Offline persistence is enabled with a 50 MB cache. |
| **Cloud Functions v2** (Node 22, asia-south1) | Every operation that involves money, stock, ownership, roles or email (35 functions; see API_DOCUMENTATION.md). |
| **Cloud Storage** | `covers/` (public), `samples/` (public), `avatars/{uid}/` (public read, owner write), `book-pdfs/` (**no client read**; streamed only by `pdfFile`). |
| **Hosting** | The Flutter web build, with an SPA rewrite and no-cache headers on JS/HTML. |
| **Cloud Messaging** | Push notifications: order updates, admin campaigns, price drops. |
| **Vertex AI (Gemini 2.5 Flash)** | The AI assistant, called from Cloud Functions with the service account. No API key exists. |
| **Secret Manager** | `SMTP_PASSWORD`, `RESEND_API_KEY`, `PAYMENT_WEBHOOK_SECRET`. |
| **Cloud Scheduler** | `hourlyJobs`: email retries, abandoned-cart reminders, birthday offers. |

## Data model (Firestore)
- **Catalogue:**
  - `books/{id}`: title, authors[], category_slugs[], hard/pdf original and selling prices, discount_percent, price_status, stock, rating, pdf_path, sample_path, cover_url, license, …
  - `categories/{slug}`: name, kind (field, genre or author), icon, color, cover_urls[], tagline, book_count.
  - `banners`, `flashSales`, `coupons/{CODE}`, `couponUsage`, `settings/app`, `counters/orders`.
- **Orders and payments:**
  - `orders/{id}`: order_number, user_id, order_items[], payments[], shipping_address, totals, status history.
  - `payments`, `digitalPurchases/{uid}_{bookId}`, `refundRequests`.
- **Reviews:** `reviews/{bookId}_{uid}` with a `likes` subcollection, and `reviewReports`.
- **Admin and system:** `emailLogs` (doc id = dedupe key), `emailTemplates`, `auditLogs`, `downloadHistory`, `pdfTokens`.
- **Per user:** `users/{uid}`, with roles[] (customer, admin, super_admin), and the subcollections cart, wishlist, addresses, library, progress, bookmarks, highlights, notifications, points, achievements, readingDays, goals.

## Security rules (summary – see `firebase/firestore.rules`)
- **Catalogue reads are public.** Archived books are visible only to admins, and to users who own them.
- **Users can only touch their own documents.** Roles, `is_active`, library, points and achievements cannot be changed by the client.
- **Cart writes are validated:** the format must be hard or pdf, the quantity 1–20, and the PDF quantity exactly 1.
- **Server-only collections.** Orders, payments, digital purchases, refunds, tokens and counters are read-only for clients and written only by Cloud Functions.
- **Direct admin book edits must keep `pdf_selling_price × 2 == hard_selling_price`.**
- **Storage:** paid PDFs have `allow read: if false`.

## Android app signing and "Continue with Google"

Google sign-in on Android only works when the SHA fingerprints of the key that signs the APK are registered with the Firebase Android app (`com.bookverse.bookverse`). Without them the app shows *"There was an error while trying to get your package certificate hash."*

- Every build is signed with `android/app/bookverse-signing.keystore` (configured in `android/app/build.gradle.kts`), so APKs built on any computer have the same fingerprints.
- Registered fingerprints:
  - SHA-1 `0e83ed120c21f9c3942f48a1cb545ba9f30f3487`
  - SHA-256 `f9cd4b0b20759929141dbf665a77890d2a1cfe25cc8011ff1eb523f7b9fcb9b7`
- If you change the key: `keytool -list -v -keystore <file>` → add both values with `firebase apps:android:sha:create <androidAppId> <sha>` (or Firebase console → Project settings → Your apps → Android) → download the new `google-services.json` into `android/app/` → rebuild.
- This is a demo key with a public password, suitable for the eProject. Use a private upload key before publishing to Google Play (and register its fingerprints plus the Play App Signing fingerprints).
