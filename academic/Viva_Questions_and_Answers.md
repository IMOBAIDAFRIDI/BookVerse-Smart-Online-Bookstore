---
title: "BookVerse – Viva Questions & Answers"
---

**1. What is BookVerse?**
A Flutter bookstore for Android and the web, running on Firebase. Each book is sold as a hard copy or as a PDF at exactly half the price. It contains 982 real, legally free books in 25 section cards.

**2. Why Flutter?**
One Dart codebase builds both the Android app and the website, with high-performance rendering (needed for the 3D animations) and a rich widget library.

**3. Why Firebase instead of your own server?**
- It is managed, scalable and secure.
- Auth, database, file storage, hosting, push and serverless functions come in one platform.
- No server administration is needed.
- Users never configure anything, because the config is compiled into the app.

**4. How do you guarantee the PDF price is exactly 50%?**
- The PDF price is never typed in. `derivePrices()` in Cloud Functions computes it in integer paisa as hard ÷ 2.
- The client uses the same formula for display.
- A Firestore rule rejects direct admin edits where `pdf × 2 ≠ hard`.
- Unit tests cover it, including the mandatory case 15,000/3,000 → 7,500/1,500.

**5. How are discounts kept honest?**
Original prices are clearly labelled as demo prices. If a price is marked *unverified*, the app shows no strikethrough and no discount badge.

**6. How is a paid PDF protected?**
- Files live in `book-pdfs/` with `allow read: if false`.
- The app calls `pdfAccess`, which checks `digitalPurchases/{uid}_{bookId}`, writes a 5-minute token and returns a link.
- `pdfFile` streams the file only for a valid token.
- The reader watermarks every page with the buyer's email.

**7. How is a payment verified?**
- The gateway (sandbox) sends an event signed with HMAC-SHA256.
- `handleGatewayEvent` verifies the signature with a timing-safe comparison inside a Firestore transaction.
- Only then is the payment marked verified and the PDFs granted. The client can never mark itself as paid.

**8. Why is Cash on Delivery not allowed for PDFs?**
A PDF is delivered instantly, so it cannot be "paid on delivery". The rule is enforced in `computeTotals()` on the server.

**9. How do you prevent overselling?**
`placeOrder` runs in a Firestore transaction. It re-reads stock, fails with `OUT_OF_STOCK`, and decrements stock atomically.

**10. How are roles handled?**
`users/{uid}.roles` contains customer, admin and super_admin. Only the `adminSetRole` function (super_admin only) can change it. Every admin function re-checks the role on the server, and the rules check it for reads.

**11. How does the AI avoid inventing books?**
1. Constraints (budget, section, format, pages) are parsed.
2. A pool of real books is fetched.
3. Gemini sees only that pool.
4. Every returned id is validated against the pool.
5. If anything fails, it falls back to the database ranking.

**12. Where are the API keys and SMTP passwords?**
In Google Secret Manager, attached only to Cloud Functions. Gemini is called with the service account, so it needs no key at all. Nothing secret is in the app.

**13. How do the emails work?**
- Emails are queued in `emailLogs`, where the dedupe key prevents duplicates.
- A trigger sends them through Gmail SMTP, with retries and exponential backoff.
- Order and payment emails attach a pdfkit-generated payment slip.

**14. Where do the 982 books come from, and is it legal?**
- Project Gutenberg (public domain), OpenStax, GoalKicker (CC BY-SA), Kuphaldt (Design Science License / CC BY), Eck and Haverbeke (CC licences).
- Licence and credit are stored per book. No copyrighted commercial book is included.

**15. Why does Christopher Marlowe have only 7 books?**
Marlowe died in 1593 and wrote only about seven plays and poems. We list all that are available rather than padding the section.

**16. How did you make the 3D animations smooth?**
- Only GPU transforms are used (`Matrix4` perspective, rotateX/Y) inside `RepaintBoundary`.
- There is one shared aurora painter and a lightweight controller per widget.
- Everything is disabled when the OS requests reduced motion.

**17. What happens when the user is offline?**
Firestore offline persistence (50 MB cache) keeps the catalogue, cart and library readable. An offline banner is shown, and writes sync when the connection returns.

**18. How did you test?**
- `flutter analyze`: 0 issues.
- 44 Flutter unit and widget tests, and 11 Cloud Functions tests.
- 20 manual end-to-end cases on the live system, including real orders and email delivery with slips.

**19. What would you add next?**
Real JazzCash/Easypaisa merchant accounts, courier API tracking, an iOS build, and recommendations based on reading history.
