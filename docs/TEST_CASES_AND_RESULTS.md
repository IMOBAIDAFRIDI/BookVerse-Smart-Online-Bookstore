# Test cases and results

**Test date:** 15-Dec-2026.
**Environment:** live Firebase project `bookverse-1214-13658`, Chrome (desktop), Flutter web release build.

## 1. Automated tests
| Suite | Command | Result |
|---|---|---|
| Static analysis | `flutter analyze` | **0 issues** |
| Flutter unit and widget tests, incl. card validation (Luhn, networks, expiry, CVV, PK mobile, sandbox tokens) | `flutter test` | **78 / 78 passed** (23-Dec-2026) |
| Cloud Functions unit tests (pricing, AI constraints, payment core: signatures, merchant/amount checks, status machine, rate limit, refund maths, JazzCash hash) | `npm test` | **23 / 23 passed** |
| Payment integration tests on the Firestore emulator | `firebase emulators:exec --only firestore "npm run test:integration"` | **18 / 18 passed** |

### Mandatory pricing acceptance test
Original Rs. 15,000 and selling Rs. 3,000 give:
- **PDF:** Rs. 7,500 → Rs. 1,500.
- **Discount:** 80% on both formats.
- **Savings:** Rs. 12,000 on the hard copy and Rs. 6,000 on the PDF.

**Result: ✅ passed** (both client and server).

## 2. Manual end-to-end tests (live system)
| # | Test case | Steps | Expected | Result |
|---|---|---|---|---|
| 1 | App opens without setup | Open the web URL | Home loads with no URL or key prompt | ✅ |
| 2 | Section cards | View home | 25 cards in 3 groups, each with 3 real covers and a book count | ✅ |
| 3 | Section page | Tap *Electrical Engineering* | 50 books, search and sort; loads in about 3 s | ✅ |
| 4 | Guest restriction | Guest taps Add to cart | "Sign in to buy this book" sheet | ✅ |
| 5 | Sign in | Customer signs in | Greeting shows the user's name | ✅ |
| 6 | Add to cart | Add a hard copy | Snack bar "Hard Copy added to cart"; badge updates | ✅ |
| 7 | Cart totals | Open cart | Original price struck through, subtotal, savings, free delivery above Rs. 5,000 | ✅ |
| 8 | COD rule | Checkout with a PDF in the cart | COD disabled: "Not available for PDF purchases" | ✅ |
| 9 | Sandbox payment | Pay with JazzCash (sandbox) | Orders BV-2026-001001 and BV-2026-001002 created; payment *verified*; status *confirmed* | ✅ |
| 10 | PDF unlock | Open My Library | Purchased PDFs listed | ✅ |
| 11 | Secure reader | Open a PDF | Reader opens with the watermark "Licensed to <email> · BookVerse" | ✅ |
| 12 | Free sample | Request `pdfFile?sample=<id>` | HTTP 200, application/pdf | ✅ |
| 13 | Order emails | After SMTP configuration | 8 emails sent through Gmail SMTP; order and payment confirmations carry `BookVerse-Payment-Slip-BV-2026-00100x.pdf` | ✅ |
| 14 | Payment slip content | Open the slip | Customer, method, transaction reference, items with original price, coupon, delivery, total, savings | ✅ |
| 15 | Permission fix | New user adds the first PDF to the cart | No permission-denied error (rules fix deployed) | ✅ |
| 16 | 3D tilt | Hover a section card | Card tilts in 3D, covers fan out, sheen follows the pointer | ✅ |
| 17 | Reduced motion | OS "reduce motion" on | Animations disabled (`Motion.reduced`) | ✅ (code path covered) |
| 18 | Covers on web | Load home | Covers render (Storage CORS set) | ✅ |
| 19 | Archived owned books | Library after the catalogue change | Old purchases still open (rule allows owners) | ✅ (rule deployed) |
| 20 | PDF download | Book page → Download PDF | Browser saves "<Book title>.pdf" | Deployed; to be demonstrated live |

## 3. Security checks
| Check | Result |
|---|---|
| Client cannot write orders, payments, digitalPurchases, roles or library (Firestore rules) | ✅ Rules deny |
| Paid PDFs not readable from Storage directly | ✅ `allow read: if false` |
| PDF link expires after 5 minutes | ✅ Token TTL 300 s |
| Gateway event with a wrong signature rejected | ✅ HMAC timing-safe compare |
| No SMTP, AI or payment secret in the app bundle | ✅ All in Secret Manager or the service account |

## 4. Payment gateway tests (15-Dec-2026)

### Automated tests
| Required test | How | Result |
|---|---|---|
| Valid Luhn card number | Dart `card_validation_test.dart` | ✅ |
| Invalid Luhn card number | Dart | ✅ |
| Invalid expiry month | Dart | ✅ |
| Expired card | Dart | ✅ |
| Invalid CVV length (3 vs 4 for Amex) | Dart | ✅ |
| Successful card payment (token → paid → PDF unlocked → email queued; full number never stored) | Emulator integration | ✅ |
| Declined card payment | Emulator | ✅ |
| JazzCash payment approval | Emulator | ✅ |
| Easypaisa payment approval | Emulator | ✅ |
| Pending payment | Emulator | ✅ |
| Payment timeout → expired → retry (new attempt) | Emulator | ✅ |
| Check Payment Status (lost webhook, no second charge) | Emulator | ✅ |
| Status-check rate limiting | Emulator | ✅ |
| Duplicate payment prevention (duplicate webhook, open-attempt reuse, single capture, single email) | Emulator | ✅ |
| Invalid webhook signature | Emulator, unit tests, and live (`401 BAD_SIGNATURE`) | ✅ |
| Incorrect payment amount → requires reconciliation | Emulator and unit tests | ✅ |
| Forged "PAID" webhook rejected by the status inquiry | Emulator | ✅ |
| Unauthorized PDF access | Emulator | ✅ |
| Automatic PDF unlocking | Emulator | ✅ |
| Refund processing (partial, full, over-refund rejected, non-admin rejected, PDF revoked) | Emulator | ✅ |
| Payment confirmation emails queued (with the payment slip PDF attachment) | Emulator; live delivery verified earlier | ✅ |
| Admin cannot mark an unpaid payment as paid | Emulator | ✅ |
| Mixed cart: delivery charged only for the hard copy; COD refused for PDFs | Emulator | ✅ |

### Not tested
- **Real gateways:** live JazzCash, Easypaisa, card, bank-transfer or other-wallet payments (no merchant credentials). The JazzCash adapter builds requests per the merchant documentation but has never been called against a real merchant account.
- **3-D Secure:** a bank-hosted 3-D Secure page (simulated in sandbox with OTP 123456).
- **Live UI test:** the new payment screens on the live site are deployed but await a live click-through demo.

## Full QA pass – 15 Dec 2026 (live site, real Chrome, signed-in customer)

Every flow was clicked through on https://bookverse-1214-13658.web.app. Bugs found were fixed, redeployed and re-tested.

| Area | Result | Bug found → fix |
|---|---|---|
| Home section cards, section page, search-in-section, sort | Pass | Header showed the *filtered* count ("0 real books") → shows the section total |
| Book details (hard/PDF selector, 50 % price, owned PDF → Read/Download) | Pass | Opened from a link there was no back arrow → back-aware app bar on all standalone pages |
| Sample reader | Pass | Closing the reader threw "ref used after dispose" → provider container captured in `initState` |
| Cart (quantity, totals, free delivery over Rs. 5,000) | Pass | — |
| Coupons | Pass | Invalid coupon showed no message; success message nearly invisible → messenger captured before `await`, white snack text |
| Checkout (review → address → payment → confirm), address validation | Pass | — |
| Payment method cards | Pass | "Other mobile wallets" icon missing; check mark overlapped the chip icon → fixed |
| JazzCash sandbox: invalid number, decline, retry, approve-without-webhook + Check Payment Status | Pass | Icons blank after an update (icon font cached for 1 day) → fonts served `no-cache` |
| Card sandbox: declined, 3-D Secure (wrong + right OTP) | Pass | CVV could not be filled by the test-card chips → chips fill the published test CVV; error text showed "[400]" → stripped |
| Paid PDF appears in My Library | **Fixed** | Library kept the list loaded before payment → refreshed on payment + live listener on the library collection |
| COD order, order tracking, cancel order | Pass | Success page said "Total paid" for unpaid COD → "To pay on delivery"; server: cancelling did not release the PDF reservation → `reservation_status: released`, no double restock |
| Invoice download | **Fixed** | Web share sheet gave no result → direct browser download + confirmation message (same for admin CSV/Excel/PDF exports) |
| Search | Pass | "sherlock" also listed "She" → fuzzy matches dropped when exact matches exist |
| AI assistant | **Fixed** | Category map used old slugs (no mystery results); Gemini 2.5 Flash retired (404) → current slugs, `gemini-3.5-flash` with fallback |
| Wishlist, profile, goals, achievements, notifications, settings, security | Pass | Avatar blank when photo fails → initials fallback; guest profile called `myStats` (401) → skipped for guests |
| Logout, login validation, login | Pass | Empty top bar on login page → back-to-home arrow |
| Admin order status | **Fixed (server)** | "Refunded" status marked online payments refunded without a gateway refund → blocked, use Admin → Payments → Refund; shop-cancelled paid orders open a refund request |

Automated after fixes: Flutter 57/57, Functions unit 24/24, payment integration 18/18, `flutter analyze` clean.

Not re-tested in this pass: admin console screens (need an admin sign-in), the Android APK on a physical phone (built successfully; shares all fixed Dart code).

### Follow-up pass (same day) – remaining customer flows

| Area | Result | Bug found → fix |
|---|---|---|
| Easypaisa (+92 number normalised), cancel payment, retry | Pass | — |
| Bank Transfer reference, copy, "Let it expire" | **Fixed** | Text said "reference below" but no reference was shown → reference box with copy button; expired/cancelled messages showed a success tick → shown as warnings |
| Other mobile wallets, webhook approve → paid automatically | Pass | Labels read "Registered Other mobile wallets mobile number" → "Wallet mobile number" |
| Order details payment label | **Fixed** | Showed raw codes ("OTHER_WALLET") → method names |
| Refund request (+ duplicate blocked) | Pass | — |
| Reorder | **Fixed** | "0 item(s) added" when all PDFs are owned → explains and links to My Library |
| Cancel an unpaid PDF order after its payment was cancelled/expired | **Fixed (server + app)** | Server refused ("can no longer be cancelled"); app kept showing "Pay now" on cancelled PDF orders → open attempts are checked with the gateway first, then cancelled; app shows "Cancelled" |
| Reviews | **Fixed (rules)** | New reviews could never be saved (rules denied reading a not-yet-existing review) → rule allows checking your own review id; errors now shown inside the form |
| Rating summary | **Fixed** | Average stayed 0.0 after a review / 4.0 after deleting it; "1 ratings"; empty bars drawn white → live average from the distribution, grammar, themed bar track |
| AI summary | **Fixed** | Retired Gemini model / truncated output → `gemini-3.5-flash` with fallback, larger output budget |
| Reader: bookmarks, contents, last page remembered, Day/Night/Sepia | **Fixed** | Page number and reading-mode button were white on the white bar in the dark app theme → reader has its own theme per mode |
| Cart remove | **Fixed** | Items could only be removed by swiping → delete button |
| Light theme, phone-size layout (390 px) | Pass | — |

Clean-up after testing: the QA review and test bookmark were deleted, the theme was set back to System, the stray cart item was removed, test order BV-2026-001010 was cancelled.

| Android "Continue with Google" | **Fixed (found by user on phone)** | "There was an error while trying to get your package certificate hash" – the APK's SHA-1/SHA-256 were not registered in Firebase → fingerprints registered, new `google-services.json`, fixed project signing key so every build matches |
