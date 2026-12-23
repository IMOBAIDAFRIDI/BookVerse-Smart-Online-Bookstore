# Installation guide

## A. Running the delivered app (no setup)
- **Web:** open https://bookverse-books.web.app in any modern browser.
- **Android:**
  1. Copy `BookVerse.apk` to the phone.
  2. Allow *Install unknown apps* for your file manager.
  3. Install the APK and open BookVerse.

  It works on Android 7+ (arm64).
- **Offline web copy:** run `START_BookVerse_Web.bat` in the submission folder. It serves the bundled web build on http://localhost:8080 and still talks to the live Firebase backend.

Users never enter a backend URL or API key. The public Firebase identifiers are compiled into `lib/firebase_options.dart`, and access is enforced by Security Rules and Cloud Functions.

## B. Building from source
Requirements:
- Flutter 3.50+ (Dart 3.10)
- Node.js 22
- Firebase CLI 14+
- Android SDK 36 (for the APK)
- Python 3.11 with `reportlab` and `pypdf` (only for rebuilding the catalogue)

```bash
flutter pub get
flutter analyze && flutter test
flutter run -d chrome
flutter build web --release
flutter build apk --release --target-platform android-arm,android-arm64
```

## C. Deploying to your own Firebase project
1. **Create the project** in the Firebase console and upgrade it to **Blaze**. Cloud Functions, Storage and Vertex AI need Blaze; a $1 budget alert is recommended.
2. **Register the apps and generate the config:**
   - Add a Web app and an Android app with package `com.bookverse.bookverse`.
   - Run `flutterfire configure` to regenerate `lib/firebase_options.dart`.
3. **Enable these services:**
   - Authentication: Email/Password and Google.
   - Firestore (`asia-south1`).
   - Storage.
   - Vertex AI API.
4. **Set the email secrets:**
   ```bash
   firebase functions:secrets:set SMTP_PASSWORD           # Gmail App Password
   firebase functions:secrets:set RESEND_API_KEY          # or "unset"
   firebase functions:secrets:set PAYMENT_WEBHOOK_SECRET  # long random string
   ```
   Then edit `firebase/functions/.env` and set `SMTP_USER`, `EMAIL_FROM` and `APP_URL`.
5. **Deploy:**
   ```bash
   firebase deploy --only firestore,storage,functions
   flutter build web --release && firebase deploy --only hosting
   ```
6. **Seed the data:**
   ```bash
   python tools/select_sections.py WORKDIR
   python tools/build_catalog_v2.py WORKDIR <project-id>
   python tools/seed_firestore.py --project <id> --token "$(gcloud auth print-access-token)"   # coupons, banners, settings
   python tools/create_demo_accounts_firebase.py --project <id> --api-key <web-api-key> --token "$(gcloud auth print-access-token)"
   ```
   - `select_sections.py` builds the catalogue plan (50 books per section).
   - `build_catalog_v2.py` downloads, typesets and uploads the books, then writes them to Firestore.
7. **Set Storage CORS** so the web app can show covers:
   ```bash
   gsutil cors set cors.json gs://<bucket>
   ```
   Use `cors.json`: `[{"origin":["*"],"method":["GET","HEAD"],"maxAgeSeconds":3600}]`.

## D. Restoring the demo database
`database/firestore_backup.json` contains every public collection (books, categories, coupons, banners, flash sales, settings, email templates). Restore it with:
```bash
python tools/restore_firestore.py database/firestore_backup.json --project <id> --token "$(gcloud auth print-access-token)"
```
