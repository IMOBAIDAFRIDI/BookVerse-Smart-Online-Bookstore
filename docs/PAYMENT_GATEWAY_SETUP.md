# Payment gateway – architecture and setup guide

**Current state: the system runs in SANDBOX mode.** The full flow works end to end: card tokenisation, wallet approval, signed notifications, status inquiry, expiry, refunds and reconciliation. A simulated gateway stands in for the providers.

**No real money moves.** No real merchant account is connected, and no claim is made that live JazzCash, Easypaisa or card payments work yet. The production adapters described below are integration points that still have to be completed and certified with each provider using genuine merchant credentials.

## 1. Payment methods
| Method | Code | Sandbox | Production |
|---|---|---|---|
| Credit Card / Debit Card | `credit_card`, `debit_card` | Official-style test cards, tokenised on the device | Needs a PCI-DSS card gateway with **hosted fields / tokenisation SDK** (e.g. your acquiring bank's gateway). Not implemented |
| JazzCash (mobile wallet) | `jazzcash` | Simulated wallet approval | `JazzCashGateway` adapter: builds the MWALLET request with `pp_SecureHash` per the JazzCash merchant documentation. **Untested against a live merchant account** |
| Easypaisa | `easypaisa` | Simulated wallet approval | `EasypaisaGateway` placeholder – requires Easypaisa merchant integration docs and credentials |
| Bank Transfer | `bank_transfer` | Simulated bank confirmation | Requires a bank/IBFT/Raast collection API. Not implemented |
| Other mobile wallets | `other_wallet` | Simulated approval | Provider-specific. Not implemented |
| Cash on Delivery | `cod` | – | Confirmed when the courier marks the order delivered. **Hard-copy-only carts** |
| Sandbox | `sandbox` | Generic test payment | Disabled automatically in production mode |

All amounts are in **PKR**. The server stores them in integer paisa.

## 2. Flow
```
Customer ─ placeOrder ─▶ order (stock reserved 30 min) + payment {status: pending}
         ─ initiatePayment(method, mobile | card token) ─▶ attempt BVP-YYYYMMDD-XXXXXXXX, expires_at
                       │ gateway.initiate()  → awaiting_customer_approval | processing | failed
Customer approves in the official app (never in BookVerse – no PIN/MPIN/OTP is asked)
Gateway ──signed POST──▶ paymentGatewayWebhook
         1 HMAC-SHA256 signature (x-bookverse-signature), timing-safe
         2 merchant id, reference, amount (paisa), currency PKR, status
         3 duplicate protection: paymentWebhooks/{event_id} is create-once
         4 STATUS INQUIRY with the gateway confirms the result
         5 Firestore transaction: payment paid → paymentTransactions/{gateway_txn_id} (create-once)
           → order paid/confirmed → PDFs unlocked + My Library → reservation finalised
         6 emails (payment confirmation with the PDF payment slip / invoice, PDF purchase, library access),
           push notification, admin notification, loyalty points
Waiting screen listens to payments/{id} in real time (Firestore) – no refresh needed.
```

**Check Payment Status.**
- `checkPaymentStatus` re-queries the gateway for the **existing** reference. It never creates a new charge.
- It is rate-limited: one check per 8 seconds and at most 40 per payment.

**Timeouts.** `paymentMaintenance` runs every 5 minutes:
- It expires stale attempts, after first asking the gateway, because a late success is honoured.
- When a reservation runs out, it cancels the unpaid order and releases the stock.

**Late or duplicate money.** A payment confirmed for a cancelled order, or a second paid attempt, becomes `requires_reconciliation`. Admins are notified and refund it. It is never fulfilled silently.

**Statuses:** pending, awaiting_customer_approval, processing, verifying, paid, failed, cancelled, expired, refunded, partially_refunded, requires_reconciliation.

## 3. Card data
1. **Validation on the device:** the Luhn (mod-10) check, network detection with length rules, MM/YY expiry, and a 3- or 4-digit CVV.
2. **Not an authorisation:** a valid Luhn check only means the number is well-formed. Only the gateway can authorise a card.
3. **Tokenisation in sandbox:** a test card is turned into an opaque token `sbx_tok_<scenario>_<nonce>` **on the device**. Only the token, the brand and the last 4 digits reach the server. Real card numbers are refused in sandbox.
4. **What is never stored:** the full card number and the CVV are never stored, logged or sent. The CVV field is cleared right after tokenisation.
5. **Production:** replace the sandbox tokeniser with the gateway's hosted fields or SDK, which return a gateway token, and support 3-D Secure redirects or OTP pages hosted by the bank.

## 4. Switching to production (after you obtain merchant accounts)
1. **Get the credentials.**
   - JazzCash: Merchant ID, Password, Integrity Salt and the sandbox/production endpoint URLs, from the JazzCash merchant portal.
   - Easypaisa: Store ID, hash key and endpoints, from Easypaisa Merchant Services.
   - Cards: an acquiring bank or PSP account with hosted-fields tokenisation and a webhook signing secret.
2. **Store the secrets in Secret Manager.** Never put them in Firestore or in the app.
   ```bash
   firebase functions:secrets:set JAZZCASH_PASSWORD
   firebase functions:secrets:set JAZZCASH_INTEGRITY_SALT
   firebase functions:secrets:set PAYMENT_WEBHOOK_SECRET
   ```
3. **Put the non-secret settings in `settings/paymentGateways`.** Only a super admin can change this document.
   ```json
   { "mode": "production",
     "enabled": { "jazzcash": true, "easypaisa": false, "credit_card": false, "debit_card": false, "bank_transfer": false, "other_wallet": false, "sandbox": false, "cod": true },
     "production": { "jazzcash": { "merchant_id": "MCxxxx", "wallet_url": "<from merchant portal>", "inquiry_url": "<from merchant portal>", "return_url": "https://bookverse-1214-13658.web.app/#/orders" } } }
   ```
4. **Webhook / IPN URL.** Register `https://asia-south1-bookverse-1214-13658.cloudfunctions.net/paymentGatewayWebhook` in the provider portal.
   - Map the provider's IPN payload to the normalised `GatewayEvent` in a provider-specific branch.
   - Verify the provider's own hash, for example JazzCash `pp_SecureHash` using `jazzCashSecureHash()`.
5. **Test and certify.** Test in the provider's sandbox, complete their certification, then switch to production mode.
   - In production mode the sandbox simulator and sandbox method are disabled automatically, on both server and client.
   - Simulated approvals are impossible in production.
6. **PCI DSS.** With hosted fields the card data never touches BookVerse, which keeps the store in the lowest PCI scope (SAQ A). Keep it that way.

## 5. Sandbox test data
| Card | Result |
|---|---|
| 4242 4242 4242 4242 (Visa) | Approved |
| 5555 5555 5555 4444 (Mastercard) | Approved |
| 4000 0000 0000 3220 | 3-D Secure – sandbox OTP **123456** |
| 4000 0000 0000 0002 | Declined |
| 4000 0000 0000 9995 | Insufficient funds |
| 4000 0000 0000 0069 | Expired card |

**Wallets and bank:** enter any valid Pakistani mobile number, e.g. `0300 1234567`. Then use the clearly labelled simulator on the waiting screen:
- **Approve:** the payment is confirmed.
- **Decline:** the payment fails.
- **Approve, notification lost:** demonstrates **Check Payment Status**.
- **Let it expire:** demonstrates the timeout.

## 6. Admin – Payment Management (`/admin/payments`)
- **Overview:**
  - KPI cards: total, today's and this month's revenue; successful, pending, failed and refunded counts; reconciliation; per-method counts for JazzCash, Easypaisa, credit, debit and COD.
  - An interactive revenue chart and a method pie chart.
- **Transactions:**
  - Search and filter by status and method.
  - Export to **Excel (.xlsx)** and **PDF**.
  - Open any transaction to see its status history, attempts and gateway events, **Re-check with gateway**, or **Refund** (full or partial, processed through the gateway; a full refund revokes PDF access).
- **Reconciliation:** payments that need review, plus rejected or unmatched webhooks.
- **Audit log:** every re-check, refund and reconciliation, with Excel export.

Admins **cannot** mark an online payment as paid. No such function exists, and the Firestore rules deny client writes to all payment collections.

## 7. Data (Firestore)
| Collection | Contents | Who can read |
|---|---|---|
| `payments` | Current state per order payment | Owner, admin |
| `paymentAttempts/{reference}` | Each gateway attempt | Owner, admin |
| `paymentStatusHistory` | Every status change | Owner, admin |
| `paymentEvents` | Gateway events | Admin |
| `paymentWebhooks/{event_id}` | Raw notifications and their verification result | Admin |
| `paymentTransactions/{gateway_txn_id}` | Captured money, create-once | Admin |
| `refunds` | Refunds | Owner, admin |
| `refundRequests` | Customer refund requests | Owner, admin |
| `paymentAuditLogs` | Admin and system actions | Admin |
| `settings/paymentGateways` | Mode and enabled methods (no secrets) | Public read; super-admin write |
| `sandboxGateway/{reference}` | The simulated provider's ledger | Server only |

**Writes:** clients can write to none of these collections; only Cloud Functions write them.
