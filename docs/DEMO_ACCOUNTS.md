# Demo accounts

These accounts exist **only for the academic demonstration**. They are not production credentials.

| Role | Email | Password | Can do |
|---|---|---|---|
| Customer | customer@demo.bookverse.pk | Demo@Reader2026 | Browse, cart, checkout, library, reviews, wishlist, AI assistant |
| **Administrator (only one)** | bookverse.co.pk@gmail.com | Set by the store owner (not shared) | The full admin dashboard (books, orders, payments, refunds, coupons, banners, reviews, emails, push) and role management |

- **Web:** https://bookverse-1214-13658.web.app. The administrator lands on the **Admin dashboard** right after signing in; an **Admin** button is also in the top bar and in the profile menu (route `/admin`).
- **Single administrator.** The store owner's verified Gmail is the only admin. The first time it signs in (email + password or *Continue with Google*), the server function `claimOwnerAdmin` checks the verified email in the sign-in token, makes it admin + super admin, removes admin rights from every other account and deletes the old demo admin logins.
- **Payments are sandbox only.** Choose *Sandbox test payment*, or JazzCash/Easypaisa/Card in sandbox mode, and no real money moves.
- **Coupons:**
  - `WELCOME10`: 10% off, minimum Rs. 1,000, up to Rs. 1,000.
  - `READMORE`: Rs. 300 off orders above Rs. 3,000.
  - `PDF20`: 20% off PDFs.
  - `EXPIRED5`: shows the expired-coupon error.
- **Firebase console:** project `bookverse-1214-13658`. Owner access stays with the student and is not shared in the submission.
