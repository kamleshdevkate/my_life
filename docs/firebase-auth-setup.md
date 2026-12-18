# Firebase Authentication setup

MyLife uses Firebase only for sign-in identity. People, lending records, payments, and all other personal finance data remain in the local SQLite database. This setup does not add Firestore, Realtime Database, phone authentication, or other paid Firebase products.

## Create and configure the Firebase project

1. Create a project in the [Firebase Console](https://console.firebase.google.com/).
2. Add an Android app with package name `com.example.my_life`.
3. In **Authentication → Sign-in method**, enable **Email/Password** and **Google**.
4. In the Firebase project’s Android app settings, add the app’s SHA-1 fingerprint. From PowerShell:

   ```powershell
   cd C:\Users\KamleshD\AndroidStudioProjects\my_life\android
   .\gradlew signingReport
   ```

   For local testing, register the debug certificate fingerprint. If you later sign releases with a different key, register that key’s fingerprint too.
5. After enabling Google sign-in and registering the fingerprint, download the updated `google-services.json` from the Firebase Android app settings and place it at `android/app/google-services.json`.

## Generate the app configuration

Install and sign in to the Firebase CLI, then install FlutterFire CLI and configure the Android app from the project root:

```powershell
firebase login
dart pub global activate flutterfire_cli
cd C:\Users\KamleshD\AndroidStudioProjects\my_life
flutterfire configure
```

Run each command on a separate line. During configuration, select the Firebase project and Android platform. FlutterFire generates `lib/firebase_options.dart`; it replaces the placeholder currently in that path. No Firebase IDs or keys are hard-coded in this repository.

Then rebuild or restart the app. Until the real configuration is generated, MyLife displays setup instructions instead of the sign-in screen.

## Test the sign-in flow

- Register with email and password, then sign out and sign back in.
- Use **Forgot password?** to request a reset email.
- Try **Continue with Google** after adding the SHA-1 and enabling the Google provider.
- Close and reopen the app to confirm Firebase restores the signed-in session.
- Sign out and confirm the login screen appears.

Firebase Authentication email/password and Google sign-in are available on Firebase’s no-cost Spark plan within its current limits. This app does not use phone/SMS authentication.
