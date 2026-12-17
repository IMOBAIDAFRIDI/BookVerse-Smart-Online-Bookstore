---
title: "BookVerse – Smart Online Bookstore"
subtitle: "eProject Proposal"
---

| | |
|---|---|
| **Student name** | ______________________ |
| **Enrollment no.** | ______________________ |
| **Batch / Group** | ______________________ |
| **Centre** | ______________________ |
| **Curriculum / Semester** | ______________________ |

# 1. Problem statement
Readers in Pakistan buy books either in physical shops, where choice is limited and travel is needed, or as scattered digital files whose origin and legality are unclear. Students also need affordable access to textbooks and programming books.

No single local store offers both a **printed copy delivered home** and an **instant, legal PDF at a fair, transparent price**.

# 2. Proposed solution
**BookVerse** is a cross-platform (Android and web) bookstore built with Flutter and Google Firebase:

- Every book is sold in two formats. The PDF always costs **exactly 50% of the hard copy**.
- Discounts are genuine: the original price is shown struck through, and unverified prices never show a fake discount.
- The catalogue is organised into **section cards** of three kinds:
  - fields (Programming, Electrical Engineering, …);
  - story genres (Horror, Mystery & Suspense, …);
  - famous authors (William Shakespeare, Christopher Marlowe, …).
- Purchased PDFs are protected: a server-side ownership check, 5-minute links and a watermark.
- Checkout offers Cash on Delivery for hard copies plus JazzCash, Easypaisa and card (sandbox).
- Order and payment emails arrive with a **PDF payment slip**.
- An **AI assistant** (Gemini) recommends only books that really exist in the catalogue.
- An **admin dashboard** manages books, orders, refunds, coupons, banners, reviews, emails and push notifications.

# 3. Objectives
1. Deliver a complete, secure e-commerce flow from browsing to delivery.
2. Enforce the business rules on the server (pricing, stock, payment verification).
3. Provide a modern, accessible, animated 3D interface.
4. Provide documentation, tests and a deployable system.

# 4. Scope
**In scope:**
- Authentication and roles.
- Catalogue and search.
- Cart, checkout, orders, library and reader.
- Reviews, wishlist, loyalty points and notifications.
- AI assistant and admin dashboard.
- Emails and push notifications.

**Out of scope:**
- Real money settlement. Payments run in sandbox mode.
- Courier API integration. Tracking numbers are entered by the admin.

# 5. Technology
| Layer | Technology |
|---|---|
| Front end | Flutter 3.50 (Dart), Riverpod, GoRouter, material_ui, pdfrx, fl_chart |
| Back end | Firebase Authentication, Cloud Firestore, Cloud Functions (TypeScript, Node 22), Cloud Storage, Hosting, FCM, Secret Manager, Cloud Scheduler |
| AI | Vertex AI – Gemini 2.5 Flash |
| Email | Gmail SMTP (nodemailer), pdfkit payment slips |
| Tools | VS Code, Firebase CLI, Android SDK, Python (catalogue pipeline), Mermaid |

# 6. Modules
1. Authentication
2. Catalogue and sections
3. Search
4. Book details
5. Cart
6. Checkout and payments
7. Orders
8. Library and reader
9. Reviews
10. Wishlist
11. Profile and loyalty
12. AI assistant
13. Notifications and email
14. Admin dashboard

# 7. Timeline
| Phase | Work |
|---|---|
| 1 | Requirements, UI design, data model |
| 2 | Catalogue, auth, cart, pricing engine |
| 3 | Checkout, payments, orders, library/reader |
| 4 | Admin dashboard, emails, AI assistant |
| 5 | Real catalogue (982 books), 3D animation, testing, documentation |
