# Set up Google Drive backup for MyLife

This guide assumes you are new to Google Cloud. Follow it once before using MyLife's **Backup & Restore** screen.

## First, the account and cost

You do **not** need to create a separate Google Cloud account. Sign in to Google Cloud Console with the same Google/Gmail account you use for Firebase. A Firebase project is also a Google Cloud project, so we will select the existing MyLife project rather than create another project.

You do **not** need to add a billing account or credit card for this setup. Keep the Google Drive API on its default Standard Tier. The Drive API currently has a no-charge allowance of 5,000 requests per day per project; a manual backup or restore makes only a few requests. The backup file does use the Google Drive storage quota belonging to the selected Google account. [Google Drive API quotas and tiers](https://developers.google.com/workspace/drive/api/guides/quotas)

This feature uses the **Google Drive API**, not **Firebase Storage**. They are separate products. Do not click an upgrade or add a billing account for Firebase Storage; MyLife does not use it. Firebase Storage has a separate Blaze-plan requirement. [Firebase Storage billing requirements](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024)

## Part 1: Open the existing MyLife Google Cloud project

1. Open [Google Cloud Console](https://console.cloud.google.com/) in your browser.
2. Sign in using the Google account connected to your Firebase project. If you are asked to accept Google Cloud terms, review and accept them.
3. At the top of the page, open the project selector (it may say **Select a project** or show a project name).
4. Select the existing project named **MyLife**. If you see more than one similarly named project, compare the project ID with Firebase:
   - Open [Firebase Console](https://console.firebase.google.com/) in another tab.
   - Open your MyLife project, then click the gear icon next to **Project Overview** and choose **Project settings**.
   - On the **General** tab, copy the **Project ID** and select the matching project in Google Cloud Console.
5. If the MyLife project is missing, first check that both consoles are signed into the same Google account. Do not create a new project as a workaround; Firebase Authentication and Drive must use the same project.

The project selector should now show MyLife as the selected project. All remaining Google Cloud steps below apply to that selected project.

## Part 2: Enable only the Google Drive API

1. In Google Cloud Console, open the navigation menu (three horizontal lines) in the upper-left corner.
2. Choose **APIs & Services → Library**. In some layouts, this is called **API Library**.
3. Search for **Google Drive API** and open the result published by Google.
4. Click **Enable**. If it says **Manage** instead, the API is already enabled; continue to Part 3.
5. If a screen asks you to enable billing or upgrade a plan, stop and check that you selected the correct project and the Google Drive API. MyLife's use of the Drive API on the Standard Tier does not require a billing account.

You do not need to enable Google Cloud Storage, Firebase Storage, Firestore, or any other API for this feature.

## Part 3: Set up the Google authorization screen

Google shows an authorization screen when MyLife asks for Drive access. It explains which app is asking and what permission the user is granting.

1. In Google Cloud Console's navigation menu, choose **Google Auth Platform → Branding**. If **Google Auth Platform** is not configured, click **Get started**.
2. Enter these details:
   - **App name:** `MyLife`
   - **User support email:** select your Gmail address
   - **Developer contact email:** enter an email address you can access
3. Save or continue through the page. You do not need to upload a logo to test the backup feature.
4. Open **Google Auth Platform → Audience**.
5. Choose **External** because you are using a personal Gmail account. (The **Internal** option is only for accounts managed by a Google Workspace organization.)
6. While the app is being tested, keep its publishing status as **Testing**. Under **Test users**, choose **Add users**, enter the Gmail address used for MyLife, and save. Add a friend's Gmail here only if they will test the app too.
7. Open **Google Auth Platform → Data Access**.
8. Choose **Add or remove scopes**. Under **Manually add scopes**, paste this exact scope:

   ```text
   https://www.googleapis.com/auth/drive.file
   ```

9. Choose **Add to table**, then **Update** or **Save**.

`drive.file` allows MyLife to create and manage its own backup file. It does not grant general access to every file in Drive. MyLife requests this same scope when you tap **Connect** in the app. [Google Drive scope guide](https://developers.google.com/drive/api/guides/api-specific-auth)

If Google asks for more scopes, do not add broad scopes such as `drive` or `drive.readonly`. The code only needs `drive.file`.

## Part 4: Check the Firebase Android app configuration

MyLife already has Firebase Authentication and the Android Google Services Gradle plugin in the project. These steps check the Firebase side of Google sign-in; they do not grant Drive access by themselves.

1. In Firebase Console, open your MyLife project.
2. Choose **Build → Authentication → Sign-in method** (some layouts call this **Authentication → Sign-in providers**).
3. Confirm **Email/Password** and **Google** are enabled. When Google is enabled, select your support email and save.
4. In Firebase, open **Project settings → General**, scroll to **Your apps**, and select the Android app with package name:

   ```text
   com.example.my_life
   ```

5. Confirm a debug **SHA-1** fingerprint is listed. If it is missing, get it from PowerShell:

   ```powershell
   cd C:\Users\KamleshD\AndroidStudioProjects\my_life\android
   .\gradlew signingReport
   ```

   Find the `debug` variant and copy the `SHA1` line. Back in Firebase Project settings, choose **Add fingerprint**, paste it, and save. This fingerprint is needed for Google sign-in on Android.

6. Download a fresh `google-services.json` from the Android app card in Firebase Project settings. Save/replace it at:

   ```text
   C:\Users\KamleshD\AndroidStudioProjects\my_life\android\app\google-services.json
   ```

   The filename must be exactly `google-services.json`. Download it again after enabling Google sign-in so it contains the OAuth client configuration. The Android Google Sign-In plugin needs a web OAuth client entry in this file. [Google Sign-In Android setup](https://github.com/flutter/packages/blob/main/packages/google_sign_in/google_sign_in_android/README.md)

7. If Android Studio shows **Code insight unavailable (related Gradle project not linked)** while you edit Gradle files, click **Link Gradle project** and select:

   ```text
   C:\Users\KamleshD\AndroidStudioProjects\my_life\android\settings.gradle.kts
   ```

   Let Gradle sync finish. This links the Android build files to Android Studio so it can inspect them.

Do not copy the native Android `implementation("com.google.firebase:...")` lines from generic Firebase tutorials into this Flutter project. The Flutter Firebase packages are already declared in `pubspec.yaml`.

## Part 5: Run MyLife and connect Drive

1. Open the MyLife project in Android Studio and start the Pixel emulator, or connect an Android phone.
2. Choose the Android device in Android Studio's device selector and press **Run**. In a terminal opened at the project root, you can instead run:

   ```powershell
   cd C:\Users\KamleshD\AndroidStudioProjects\my_life
   flutter run -d emulator-5554
   ```

   If your emulator has a different device ID, run `flutter devices` and use the ID shown there.

3. Sign in to MyLife with your Firebase account. The Firebase email must match the Google account you want to use for Drive.
4. From the dashboard, tap the cloud icon in the top bar to open **Backup & Restore**.
5. Tap **Connect**. Android/Google will ask you to choose a Google account and separately grant Drive access. Select the same email you used for MyLife. If the emails do not match, MyLife refuses the connection.
6. Tap **Back up now**. Wait for the success message. MyLife creates `My Drive/MyLife/MyLife_Backup.mylife`.
7. Add a test transaction and back up again. MyLife updates its existing file instead of making another backup file.
8. To test restore on a second phone, install the same app, sign in with the same Firebase email, connect the same Google Drive account, and choose **Restore from Drive**. Read and confirm the replace warning. Restore replaces that phone's current transaction database with the backup.

## If authorization fails

- **Drive API is disabled:** return to Google Cloud Console → **APIs & Services → Library**, select Google Drive API, and enable it.
- **Access blocked / app in testing:** check Google Auth Platform → **Audience** and add the account as a test user.
- **Google account mismatch:** disconnect or switch the Google account in the Android account picker, then connect the account whose email matches your Firebase login.
- **Google sign-in configuration error:** confirm Firebase Google sign-in is enabled, the debug SHA-1 is registered, and the latest `google-services.json` is in `android/app/`.
- **No backup found:** first make a backup on the original phone using the same Firebase and Google account.
- **Drive access expired:** tap **Connect** again and grant the permission again.
- **Out of Drive space:** free space in that Google account's Drive, then retry.

For an External app that remains in Testing, Google may expire refresh tokens for non-basic scopes after seven days. You might need to reconnect Drive after that. Add every tester as a test user. [OAuth testing behavior](https://developers.google.com/identity/protocols/oauth2)

## Privacy note

The selected Drive backup flow does not ask for a separate backup recovery password. MyLife uploads the SQLite database without encrypting the entire file first. People, money transactions, and payments are readable to anyone who can access the backup file. Password Manager entries are encrypted individually inside SQLite using the separate four-digit vault PIN; the backup contains those encrypted entries, not their plaintext contents. Four digits are susceptible to offline guessing if someone obtains a database backup. A restored vault needs the same PIN. Google Drive applies its account permissions and encryption at rest. Do not store extremely sensitive secrets in the finance records or rely on a four-digit PIN to protect them from a determined attacker with a copy of the backup.
