# ToolRent Pro (Shop app) — Play Store release

Package `com.toolrent.shop` · first release version `1.0.0+1`
(`pubspec.yaml`). Upload an **.aab**, not an APK.

How signing works now: `android/app/build.gradle.kts` reads
`android/key.properties` (gitignored) and release-signs with your
upload keystore. If that file is missing, release builds fall
back to the debug key with a loud warning so they still compile —
**never upload a debug-signed bundle to Play**; Play rejects it
anyway.

## 1. Create the upload keystore (once, ever)

Keep it **outside the repo**. In PowerShell:

```powershell
keytool -genkeypair -v -keystore E:\WORKS\toolrent-upload-keystore.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

It asks for a keystore password, your name/org details (anything
sensible — this is the upload-key identity), then a key password
(press Enter to reuse the keystore password; simpler).

If `keytool` is not recognised, use the JDK bundled with Android
Studio (adjust the path if yours differs):

```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -v -keystore E:\WORKS\toolrent-upload-keystore.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

### ⚠️ Back it up before anything else

Copy `toolrent-upload-keystore.jks` **and** both passwords to at
least two safe places (password manager + a second drive/cloud
folder only you control). Never commit it to GitHub, never send
it in chat/WhatsApp. With Play App Signing, Google holds the app
signing key and this is only the *upload* key — losing it can be
reset through Play Console support, but it is slow and painful.
Treat it as irreplaceable.

## 2. Create android/key.properties

Copy `android/key.properties.example` to `android/key.properties`
and fill in the real values:

```properties
storeFile=E:/WORKS/toolrent-upload-keystore.jks
storePassword=<your keystore password>
keyAlias=upload
keyPassword=<your key password>
```

Forward slashes in `storeFile` avoid escaping problems on
Windows. `key.properties`, `*.jks` and `*.keystore` are already
in `.gitignore` — check `git status` before committing anything
and confirm neither file ever shows up.

## 3. Test the release build on your phone first

From the repo root: merge the PR, `git pull`, then:

```powershell
cd toolrent-shop
flutter pub get
flutter build apk --release
```

Install `build\app\outputs\flutter-apk\app-release.apk` on your
phone. If the debug build is already installed, uninstall it
first — Android refuses to replace an app signed with a
different key. Log in as a shop user and check: login, dashboard,
tools + photo, a rental, invoice PDF, notification arrival,
maintenance/force-update/payment screens still behave.

## 4. Build the AAB

```powershell
flutter build appbundle --release
```

Output: `build\app\outputs\bundle\release\app-release.aab`

Sanity check it is upload-signed, not debug-signed (optional):

```powershell
keytool -printcert -jarfile build\app\outputs\bundle\release\app-release.aab
```

The certificate should be the one you just created (alias
`upload`), **not** "Android Debug".

## 5. Upload to Play Console — internal testing first

Do not go straight to production. In Play Console for
**ToolRent Pro** (`com.toolrent.shop`):

1. **Testing → Internal testing → Create new release.**
2. Accept **Play App Signing** when offered (Google manages the
   app signing key; your keystore is the upload key).
3. Upload `app-release.aab`, add short release notes, save,
   review, and roll out to internal testing.
4. Add yourself as a tester, open the opt-in link on your phone,
   install from Play, and repeat the smoke test in step 3 on the
   Play-delivered build.
5. Only then promote the same release towards production.

Before production can go live, the dashboard **App content** and
**Store listing** tasks must be complete. Copy-paste answers
(descriptions, category, content rating, target audience, ads,
financial features, data safety) are prepared in the Play
Console pack Muse gave you, with the 512×512 store icon and
1024×500 feature graphic. Two known blockers from that pack:

- **Privacy policy URL is required**, plus an account/data
  deletion request route — neither exists yet; do not submit
  without them.
- **Reviewer test login:** create a test shop + shop-admin in
  the Admin app and put that login in **App access** (throwaway
  password, never your super-admin password), because reviewers
  cannot create a shop account themselves.

Also take at least 2 phone screenshots (Dashboard, Tools,
Rentals) for the listing. Note: personal developer accounts
created after 13 Nov 2023 may have to run closed testing with
12 testers for 14 days before production access — check the
dashboard banner.

## 6. Every future release

1. Bump `version:` in `pubspec.yaml` — the `+N` build number
   must increase for every upload (e.g. `1.0.1+2`). Play
   rejects a bundle whose version code was already uploaded.
2. `flutter build appbundle --release`, upload to internal
   testing first, smoke-test, then promote.
3. **Only after the new version is live on Play**, raise the
   stored version in Admin → Settings → Version Management to
   force old installs to update. Doing it before Play has the
   build locks users out with nowhere to update.
