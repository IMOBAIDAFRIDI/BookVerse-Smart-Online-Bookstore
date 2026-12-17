# API reference – Cloud Functions

**Region:** `asia-south1`.

**How to call them:**
- **Callable functions** are invoked from Flutter with `FirebaseFunctions.instanceFor(region: 'asia-south1').httpsCallable(name)`, through the helper `callFn()` in `lib/core/services/firebase_providers.dart`. The caller's Firebase ID token is checked automatically.
- **Errors** are raised as `HttpsError` with a message of the form `CODE: human text`, for example `COD_NOT_ALLOWED: …`. The app turns these into friendly messages in `AppException.from`.

## Commerce
| Function | Type | Input | Output / effect |
|---|---|---|---|
| `quoteCart` | callable | `{coupon?}` | Authoritative totals: subtotal_original, subtotal, product_savings, coupon_discount, delivery_fee, grand_total, cod_allowed, errors[] |
| `placeOrder` | callable | `{payment_method, address_id?, coupon?, idempotency_key}` | Runs as a transaction: checks stock, creates order `BV-YYYY-NNNNNN`, records coupon usage, decrements stock, creates the payment, clears the cart, queues emails |
| `startPayment` | callable | `{payment_id}` | Payment summary: amount, order number, environment, enabled methods |
| `initiatePayment` | callable | `{payment_id, method, mobile?, card?: {token, brand, last4}}` | Creates attempt `BVP-…` (or returns the open one). Status `awaiting_customer_approval` or `processing` |
| `sandboxGatewayAction` | callable | `{payment_id, action: approve\|approve_without_webhook\|decline\|expire, otp?}` | **Sandbox only.** Simulates the customer in the wallet or bank app |
| `paymentGatewayWebhook` | HTTPS POST | Signed `GatewayEvent` with an `x-bookverse-signature` header | Verifies signature, merchant, amount, currency and duplicates, then **confirms with the status inquiry** before fulfilling. The only path that unlocks PDFs |
| `checkPaymentStatus` | callable | `{payment_id}` | Rate-limited gateway status inquiry for the existing transaction |
| `cancelPayment` | callable | `{payment_id}` | Cancels the open attempt (checks the gateway first) |
| `paymentMaintenance` | schedule, every 5 min | – | Expires attempts, releases unpaid reservations, catches late payments |
| `cancelOrder` | callable | `{order_id, reason}` | Customer cancellation while pending or confirmed; restocks |
| `requestRefund` | callable | `{order_id, reason}` | Creates `refundRequests` |
| `reorder` | callable | `{order_id}` | Copies the order's items back into the cart |

## Library and PDFs
| Function | Type | Input | Output |
|---|---|---|---|
| `pdfAccess` | callable | `{book_id, kind: read\|download}` | `{url, expires_in: 300, watermark}`. Checks `digitalPurchases`, logs `downloadHistory` |
| `pdfFile` | HTTPS | `?token=…` or `?sample=<bookId>` | Streams the PDF from private Storage. Downloads are saved as `"<Book title>.pdf"`; samples are public |
| `recordReading` | callable | `{book_id, seconds, page, total_pages, mode}` | Saves progress, reading days, streak and achievements |
| `myStats` | callable | – | Books read, minutes, streak, achievements, goals |

## Account
| Function | Type | Notes |
|---|---|---|
| `onUserCreated` | Auth trigger | Creates `users/{uid}` with roles `["customer"]` and 100 welcome points |
| `accountEmail` | callable | `{template: welcome\|password_changed}` |
| `deleteAccount` | callable | Deletes the user's data and Auth account |
| `signOutEverywhere` | callable | Revokes refresh tokens |

## AI
| `assistant` | callable | `{message, history[]}` → `{reply, book_ids[], fallback}`, or `{mode:'summary', book_id}` → `{reply}` |
|---|---|---|

## Admin (every function re-checks the `admin` / `super_admin` role)
| Function | Input | Notes |
|---|---|---|
| `adminUpsertBook` | book fields | PDF prices are **derived on the server** (exactly 50%); validates original ≥ selling |
| `adminSetFiles` | `{book_id, pdf_path?, sample_path?}` | Attaches uploaded Storage files |
| `adminUpdateOrderStatus` | `{order_id, status, note?, tracking?, location?}` | Enforces valid status transitions; COD is verified on delivery; sends emails and push |
| `adminResolveRefund` | `{request_id, approve, note?}` | An approved refund revokes the PDF access |
| `adminRevokePdf` | `{purchase_id, reason}` | |
| `adminSetRole` | `{user_id, role, grant}` | super_admin only |
| `adminDashboard` | `{days}` | Revenue, orders, top books, low stock, chart series |
| `adminSendPush` | `{title, body, route?, audience}` | FCM multicast |
| `adminPaymentStats` | `{days}` | Revenue (total, today, month), counts per status and method, daily series |
| `adminRecheckPayment` | `{payment_id}` | Gateway status inquiry (audited); cannot mark paid by hand |
| `adminRefundPayment` | `{payment_id, amount?, reason}` | Full or partial refund through the gateway; a full refund revokes PDFs |
| `adminRetryEmail` | `{id?}` | Retries one email, or all queued/failed/skipped |

## Triggers and schedules
| Function | Event |
|---|---|
| `onEmailQueued` | `emailLogs/{id}` created |
| `onNotificationCreated` | `users/{uid}/notifications/{id}` created → FCM push |
| `onBookUpdated` | Price history, wishlist price-drop and back-in-stock alerts |
| `onReviewCreated` / `onReviewUpdated` / `onReviewDeleted` | Verified-purchase badge, rating summary, reviewer achievement |
| `hourlyJobs` | Every 60 minutes: email retries, abandoned-cart reminders, birthday offers |
