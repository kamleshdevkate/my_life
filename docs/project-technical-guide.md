# MyLife: Flutter and Dart technical guide for web developers

This guide explains how the current MyLife app is put together. It assumes you already understand web UI, APIs, databases, and server/client responsibilities, but are new to Flutter and Android app packaging.

## 1. The short mental model

| Web development concept | MyLife / Flutter equivalent |
| --- | --- |
| JavaScript or TypeScript | Dart, the language used to write this app |
| React, Vue, or another UI framework | Flutter, the UI framework and rendering engine |
| DOM elements and CSS | A tree of Flutter widgets, styled with Dart values and themes |
| Browser app entry point | `lib/main.dart` |
| React component | Usually a Dart class extending `StatelessWidget` or `StatefulWidget` |
| Component state / state store | `setState` for local screen state; Provider and `AppProvider` for shared app data |
| Browser router | Flutter's `Navigator` and routes |
| Browser local database / IndexedDB | SQLite in the app's private device storage |
| Backend API / identity provider | Firebase Authentication for identity; Google Drive API for optional backup |
| `npm` dependencies | Flutter/Dart packages declared in `pubspec.yaml`, resolved by `flutter pub get` |
| Web build and deploy | Flutter build creates an APK; install or share that APK separately |

Dart and Flutter are different things: **Dart is the programming language; Flutter is the framework that uses Dart to build the interface and app.** Flutter's widgets are not HTML elements. Flutter paints its own interface inside a small native Android activity.

## 2. What this app does today

MyLife records money lent to or borrowed from people. It groups entries by person, calculates each person's net balance, and keeps payment history. The important data and current architecture are:

- People, transactions, and payments are stored in SQLite on the device.
- Firebase Authentication handles sign-in identity. It does not store transaction data.
- Optional backup and restore copies the SQLite database to the user's Google Drive when the user chooses those actions.
- Password Manager stores credentials in the same private SQLite database, but encrypts each complete entry before saving it.
- To-Do tasks are stored in SQLite. Date-and-time reminders use local Android notifications and do not need a server or internet connection.
- Daily Journal entries are encrypted in SQLite with the same key as Password Manager. Opening the journal requires the same 4-digit vault PIN; existing plain-text entries are encrypted on the first unlock. Entries can be searched and are listed newest date first.
- The app does not automatically sync personal records between devices and does not use Firestore or Firebase Storage for them.
- Firebase Hosting serves the public MyLife homepage and privacy policy used by the OAuth consent page. It is a small website, separate from the Android app and its transaction database.

```text
Android launcher
    -> Android MainActivity (native Flutter host)
        -> lib/main.dart (Dart startup)
            -> MyLifeApp (theme and auth/setup routing)
                -> AuthGate -> Login/Register -> Dashboard -> feature screens

Money screen -> AppProvider -> AppDatabase -> private SQLite database on device
Login screen -> AuthService -> Firebase Authentication
Backup screen -> BackupService -> GoogleDriveService -> Google Drive API
Password Manager -> PasswordVaultService -> encrypted entries in SQLite
Daily Journal -> PasswordVaultService -> PIN gate and encrypted entry text in SQLite
```

## 3. Repository map

```text
my_life/
|-- lib/                    Dart app code; most feature changes go here
|-- android/                Android host, manifest, Gradle config, icons, native resources
|-- ios/, macos/, web/ ...  Flutter platform wrappers; each has platform-specific setup
|-- test/                   Flutter tests
|-- docs/                   Setup guides and this guide
|-- site/                   Static homepage/privacy policy deployed with Firebase Hosting
|-- pubspec.yaml            App name, Dart SDK constraint, version, dependencies
|-- pubspec.lock            Exact resolved package versions for repeatable builds
|-- firebase.json           Firebase CLI configuration; Hosting files come from site/
|-- .firebaserc              Firebase project alias used by Firebase CLI
|-- build/                  Generated build outputs, including APKs; do not edit by hand
```

Important files under `lib/`:

| File or folder | Responsibility |
| --- | --- |
| `main.dart` | Initializes Flutter plugins and Firebase, creates the shared provider, then mounts the app. |
| `firebase_options.dart` | FlutterFire-generated Firebase settings. Do not invent or hand-edit project IDs here. |
| `app/app.dart` | Root `MaterialApp`, app title/theme, and choice between authentication flow and setup screen. |
| `app/app_theme.dart` | Shared colors and Material styling. |
| `app/app_provider.dart` | Loads transactions, calculates person summaries/totals, and coordinates data operations. |
| `core/database/app_database.dart` | SQLite schema, queries, inserts, edits, deletes, and safe database snapshot/restore. |
| `core/utils/money_format.dart` | Converts between user-entered rupee text and integer paise. |
| `core/widgets/common_widgets.dart` | Reusable UI shared by feature screens. |
| `features/auth/` | Login, registration, password reset, Firebase setup guidance, and Firebase Auth service. |
| `features/dashboard/` | Main screen shown after sign-in. |
| `features/money_management/models/` | Typed Dart objects for transactions, payments, people, and history rows. |
| `features/money_management/screens/` | Overview, person details, transaction/payment forms, and history screens. |
| `features/backup_restore/` | Backup/restore screen and the Drive/backup services. |
| `features/password_manager/` | Vault screen, credential model, and encryption/key-derivation service. |
| `features/todo/` | Task screen/model and local notification scheduling for due-date reminders. |
| `features/diary/` | Daily Journal screen/model; same vault PIN as Password Manager, encrypted searchable entries, date sorting, and a large editor with Previous/Next navigation. |

## 4. Flutter UI basics

### Widgets are the UI building blocks

A Flutter screen is a nested widget tree. For example, `MaterialApp -> Scaffold -> SafeArea -> ListView -> Card -> Text` describes the app shell, page layout, and visible content. The `build()` method describes what the UI should look like for the current state; Flutter renders that description on screen.

Unlike HTML/CSS, you usually arrange widgets with `Row`, `Column`, `Padding`, `Expanded`, and constraints. Shared design values belong in `app_theme.dart` instead of being repeated on every screen.

### Stateless and stateful widgets

- `StatelessWidget` is for a widget whose appearance depends on its inputs and shared data, but which does not own changing local fields.
- `StatefulWidget` is for a screen with local changes such as form text controllers, a selected date, validation messages, or a loading spinner.
- `setState(() { ... })` tells Flutter to rebuild that stateful widget after a local value changes. It is similar to updating component state in React.

### BuildContext, navigation, and forms

- `BuildContext` identifies where a widget sits in the widget tree. It lets code access inherited things such as theme, screen size, Provider, and navigation.
- `Navigator.push(...)` opens a page; `Navigator.pop(context)` closes the current page and returns to the previous one.
- A `Form` groups input fields. A validator returns an error string when input is invalid, or `null` when it is valid.
- `mounted` checks whether a screen is still on screen after an `await`. Check it before using that screen's context or calling `setState` after an asynchronous operation.

### Dart asynchronous code

Mobile storage, Firebase, and internet operations take time. Dart represents one result that will arrive later with a `Future<T>`, and a continuing series of updates with a `Stream<T>`.

```dart
final rows = await database.getTransactions(); // wait for one result
```

`await` suspends that function while the work continues; it does not intentionally freeze the screen. A `try/catch/finally` block is commonly used to show errors and always clear a loading state. `AuthGate` listens to Firebase's ongoing sign-in stream using `StreamBuilder`.

## 5. Startup and app state flow

`lib/main.dart` is the Dart entry point. It calls `WidgetsFlutterBinding.ensureInitialized()` before initializing native plugins, initializes Firebase using `DefaultFirebaseOptions.currentPlatform`, creates `AppProvider`, starts loading SQLite data, and calls `runApp()`.

`lib/app/app.dart` creates the root `MaterialApp`. If Firebase setup succeeded, it creates `AuthService` and `AuthGate`. If initialization fails, it shows `FirebaseSetupScreen` so the failure is visible rather than silently pretending sign-in works.

`AppProvider` extends `ChangeNotifier`. This is a shared state object available to screens through the `provider` package:

```text
context.read<AppProvider>().addTransaction(...)
    -> AppProvider calls AppDatabase
    -> SQLite writes the row
    -> AppProvider reloads data and calls notifyListeners()
    -> widgets using context.watch<AppProvider>() rebuild
```

Use `context.read` for an action that should not subscribe the widget to updates. Use `context.watch` when the widget should rebuild as provider data changes. The screen handles presentation, the provider coordinates app state, and the database helper owns SQL and persistence.

## 6. Money data and SQLite

`AppDatabase` creates and opens `mylife.db` in the app's private data directory. Android isolates this storage per app; other apps and normal file browsing screens cannot freely read it. No Android storage permission is needed for this database.

The database has these main tables:

| Table | Stores |
| --- | --- |
| `people` | A person's name, unique without regard to capitalization. |
| `money_transactions` | An original lent/borrowed amount, its person, date, optional expected date, and description. |
| `payments` | A repayment linked to one original transaction. |
| `password_vault_settings` | Random salt and encrypted verification marker for the separate 4-digit vault PIN. |
| `password_vault_entries` | Ciphertext for each complete credential entry. Only row ID and timestamps remain outside the ciphertext. |
| `todo_tasks` | Task title, notes, optional due date/time, priority, reminder state, and completion state. |
| `journal_entries` | Entry date and encrypted journal text. Existing entries are encrypted with the current vault key when the journal is first unlocked. |

The journal and Password Manager share one vault PIN and encryption key. Resetting the vault makes both password records and journal text encrypted with the old key unreadable. The app warns about this before a reset.

Money is stored as integer **paise**, not floating-point rupees. For example, Rs 40.50 is stored as `4050`. That avoids decimal rounding mistakes. A person's summary combines all their transactions: money lent contributes a positive amount owed to you, and money borrowed contributes a negative amount. Payments reduce the remaining amount on their linked transaction. Separate original entries stay visible in history even when they offset each other in the person's net balance.

The current schema version is 4. Version 2 adds the password vault tables, version 3 adds To-Do tasks, and version 4 adds Daily Journal entries. `onUpgrade` applies each missing migration in order. When a backup from an older version is restored, its staged database runs these migrations before validation. Changing only the new-database creation code would not update existing phones.

## 7. Sign-in: Firebase Authentication

`AuthService` wraps Firebase Authentication calls so UI screens do not need to call Firebase directly. It supports email/password registration, sign-in, password reset, Google sign-in, and sign-out. `AuthGate` listens for the current user and routes to the dashboard or login screen.

Firebase Authentication stores identity/session information. **It does not contain the SQLite people, transactions, or payments.** Therefore signing into the same Firebase account on another phone does not by itself transfer those records.

The project has real FlutterFire configuration in `lib/firebase_options.dart` and Android's Google Services configuration in `android/app/google-services.json`. Firebase setup and provider settings are described in [`firebase-auth-setup.md`](firebase-auth-setup.md).

## 8. Manual Google Drive backup and restore

Drive access is a separate authorization from signing in to MyLife. Firebase login identifies the MyLife user; the Backup & Restore screen separately requests permission to use that user's Google Drive. The selected Drive email must match the email on the MyLife account.

When the user taps **Back up now**:

1. `AppDatabase` makes a consistent SQLite snapshot, including pending SQLite journal data.
2. `BackupService` passes the snapshot to `GoogleDriveService`.
3. `GoogleDriveService` uses the Google Drive API and the narrow `drive.file` scope to create or update `My Drive/MyLife/MyLife_Backup.mylife`.
4. It updates MyLife's own backup instead of accumulating duplicates.

Restore downloads that file, checks that it is a valid supported MyLife SQLite database, replaces the local database safely, reloads the provider, and reschedules active task reminders. Restore replaces the current device's MyLife records, including finances, password vault ciphertext, tasks, and journal entries; the screen asks before continuing.

The backup is **not encrypted by MyLife before upload**. Google Drive account permissions and encryption at rest apply, but anyone with access to the Drive file can read its SQLite contents. The user starts backup/restore manually. There is no automatic sync. Drive API setup, OAuth test users, and troubleshooting are in [`google-drive-backup-setup.md`](google-drive-backup-setup.md).

The Google Auth Platform project is currently configured as **External / Testing**. Only Google accounts listed under **Test users** can grant Drive access. Test users may see an unverified/testing warning, and Google may expire the Drive authorization after seven days, requiring the user to connect again. Keep it in Testing during development; publishing it for general use is a separate launch and verification decision.

The Drive service sends HTTPS requests to Google's Drive API from Dart using `HttpClient`; it does not send transaction data to a MyLife-operated server.

## 9. Password Manager: encrypted local vault

The Dashboard's Password Manager card opens `PasswordManagerScreen`. The first visit asks the user to create a four-digit numeric PIN; later visits ask them to unlock the vault with it. Daily Journal uses the same PIN and key. This is **not** the Firebase/MyLife sign-in password. Forgetting the PIN means the vault cannot be decrypted. **Reset vault** deletes password entries and makes journal entries encrypted with the old key unreadable, but leaves money records alone.

`PasswordVaultService` uses PBKDF2-HMAC-SHA256 (600,000 iterations) with a per-vault random 16-byte salt to derive a 256-bit key from the PIN. It uses AES-256-GCM to encrypt a JSON payload containing each entry's title, username, password, website, and notes. AES-GCM authenticates the encrypted payload so modified ciphertext will fail to decrypt. Random nonces are generated for each encryption. SQLite stores the salt, an encrypted check value, and ciphertext; it does not store the PIN or plaintext copies of those entry fields.

A four-digit PIN has only 10,000 possible values. The key derivation makes guessing more expensive, but a person with a copied database or Drive backup can try guesses offline, without the app's lock screen. This PIN is a convenience choice and provides less protection than a long master password. Users should protect access to their device and Drive account and avoid storing extremely sensitive credentials.

The derived key is held in memory only while the vault is unlocked and is destroyed when the user locks the vault or the app goes to the background. Decrypted entries and form controllers are cleared at that time. The password can be shown on demand; copying it clears the clipboard after 30 seconds when the clipboard still contains that same value. Android may briefly show its own clipboard preview. The generator uses a cryptographically secure random source.

Because the vault rows are in `mylife.db`, manual Drive backups include their encrypted payloads. A restored vault can be unlocked with the same PIN. The rest of the SQLite backup is not encrypted as a whole: people, lending/borrowing records, and payments remain readable to someone who can access the backup file. This first version does not include browser autofill, biometric unlock, or cloud password sync.

## 10. APIs, internet, Hosting, and servers

An API is a contract that lets one program request data or actions from another. MyLife currently uses:

- **Firebase Authentication APIs** for account sign-in and session changes.
- **Google Drive API** for the user's optional manual backup and restore.
- **No app-specific backend API for money records.** SQLite reads/writes stay on the device.

The Android manifest declares `android.permission.INTERNET` because sign-in and Drive access need network connections. It does not request broad photo, document, contact, location, or microphone access. Google Drive permission is granted through Google's account/consent flow, not by granting Android access to all phone files.

Firebase Hosting is a separate service used for two static public web pages: `site/index.html` (homepage) and `site/privacy.html` (privacy policy). Firebase CLI reads `firebase.json`, serves files from the `site` directory, and deploys them to the Firebase project URLs. These pages explain the app and its OAuth data use; Hosting does not contain or synchronize the local transaction database.

To add a future backend API, keep HTTPS request/response code in a service/repository layer. Do not put server passwords or private service-account keys in Dart code or an APK: APK contents can be inspected. A UI check is not server authorization; the server must authenticate and authorize every protected request.

## 11. Android project, app identity, and permissions

Flutter targets Android through files under `android/`:

- `android/app/src/main/AndroidManifest.xml` tells Android that the app is named **MyLife**, gives it its launcher icon, declares internet access, and registers the launch activity.
- `android/app/src/main/kotlin/com/example/my_life/MainActivity.kt` is a small native host. Flutter draws the app UI inside it; most app behavior remains in Dart.
- `android/app/build.gradle.kts` configures the Android application module, package ID, SDK values, version mapping, plugins, and signing.
- `android/gradle/wrapper/` pins the Gradle version used by builds.
- `android/app/src/main/res/` contains Android launcher icons and startup theme resources.

The app's Android **application ID is `com.example.my_life`**. Android uses that ID to distinguish this app from other apps. The display name (`MyLife`) and APK filename (`app-release.apk`) are separate things.

For future personal-file access, prefer Android's system file picker so the user selects a specific file. Camera, photos, contacts, location, and microphone each have different Android permission rules and should only be requested for a clear feature. A manifest declaration alone is not the same as the user granting permission.

## 12. Build, install, and update an APK

From PowerShell at the project root:

```powershell
flutter devices
flutter run -d <device-id>                 # build, install, and launch debug app
flutter build apk --release                # build the shareable release APK
```

If Flutter isn't on your PATH, use its full path:

```powershell
& 'D:\FlutterDev\SDK\flutter_windows_3.47.5-stable\flutter\bin\flutter.bat' build apk --release
```

The APK is written to:

```text
build\app\outputs\flutter-apk\app-release.apk
```

The project version in `pubspec.yaml` is currently `1.0.5+6`. The part before `+` is the user-visible version name; the number after `+` becomes Android's version code. Increase that build number for later updates.

An in-place Android update needs the same application ID and signing key as the installed copy, with a compatible (normally higher) version code. This project currently signs release builds with the local **debug key**, which is acceptable for personal testing on the same computer but is not a production release setup. Do not uninstall the old app to work around a signature error: uninstalling can remove its local SQLite records. If the old package/signature is incompatible, stop and investigate before removing anything.

## 13. Android Studio, emulator, and Flutter workflow

Android Studio is the IDE. The Flutter plugin adds Dart editing, Flutter run configurations, hot reload, and widget tools. The Android plugin and Android SDK provide Gradle, platform tools, and the emulator. The emulator is a virtual phone; the selected device in the toolbar is where Flutter installs the app.

For normal development, open the **project root** (`my_life`), select an Android emulator or connected phone, and run the Flutter configuration or `flutter run`. Do not run `lib/main.dart` as a plain Dart script: the app needs Flutter's engine and Android plugins. While `flutter run` is attached, pressing `r` in its terminal performs a hot reload for many Dart UI changes. Native Android or plugin configuration changes usually require a full rebuild/restart.

Use Android Studio's **Logcat** for Android system/plugin messages and the Flutter **Run** console for Dart output. A black screen or a failed launch is easier to investigate from the first actual exception than from generic Gradle warnings.

## 14. Dependencies and useful commands

Dependencies live in `pubspec.yaml`, similar to `package.json`:

| Package | Role |
| --- | --- |
| `provider` | Makes `AppProvider` available to screens and rebuilds consumers on changes. |
| `sqflite`, `path` | SQLite database access and safe path handling. |
| `firebase_core`, `firebase_auth` | Firebase initialization and account sign-in. |
| `google_sign_in` | Google account and Drive authorization flow. |
| `cryptography` | AES-GCM encryption and PBKDF2 key derivation for the password vault. |
| `cryptography_flutter` | Native/optimized crypto implementations where available, including Android. |
| `flutter_test` | Test support during development. |

Useful commands:

```powershell
flutter pub get       # resolve packages after changing pubspec.yaml
dart format lib       # format Dart files
flutter analyze       # run static analysis
flutter test          # run project tests
flutter devices       # list connected phones and emulators
```

## 15. A practical roadmap for a web developer

Learn only the mobile differences needed to ship features safely:

1. **Flutter UI:** widgets, layout constraints, `StatefulWidget`, forms, navigation, theme, and responsive sizing.
2. **Dart async:** `Future`, `Stream`, `async`/`await`, exceptions, and avoiding updates after a screen is disposed.
3. **State and storage:** follow one feature through screen -> provider -> database; learn SQLite schema migrations and offline behavior.
4. **Android Studio and devices:** run configurations, emulator/device selection, hot reload, Logcat, and Flutter Run output.
5. **Identity and APIs:** distinguish Firebase Authentication from app data storage; understand OAuth consent, scopes, tokens, HTTPS, and server authorization.
6. **Android platform rules:** application ID, manifest, runtime permissions, app-private files, system pickers, signing keys, and update behavior.
7. **Release basics:** debug vs release builds, version codes, APK vs Play Store app bundles, backups, and testing upgrades without deleting user data.

You can read most Dart code with your existing programming background. Focus your learning time on Flutter's widget/state model, async plugin boundaries, mobile storage and permissions, and the Android build/sign/update cycle.

## 16. Module-by-module technical walkthrough

This section follows the app from a tap on the screen through the Dart code and into its final destination. In a web app, you might describe this as a component calling a state layer, which calls a repository or API. MyLife uses the same idea, though some screens call SQLite directly when there is no shared app state to coordinate.

A typical flow is:

```text
Tap or form submit
  -> screen callback / handler
  -> validate and convert user input
  -> provider or feature service
  -> AppDatabase (SQLite), Firebase, or Google Drive
  -> update local screen state or notify Provider listeners
```

`Future` and `async`/`await` matter because most database, crypto, notification, and network calls finish later. While a handler is waiting, Flutter can continue drawing the interface. Before changing state after an `await`, screens commonly check `mounted`; it means that screen still exists in the widget tree.

### Authentication: create account, sign in, and recovery

Start with `lib/features/auth/screens/login_screen.dart` and `register_screen.dart` for the forms, then follow calls into `lib/features/auth/services/auth_service.dart`. `lib/features/auth/widgets/auth_widgets.dart` contains shared form controls and error presentation.

The app starts in `lib/main.dart`. It initializes Flutter bindings and Firebase, creates the shared `AppProvider`, then mounts `MyLifeApp`. `lib/app/app.dart` creates the root `MaterialApp` and auth services. `AuthGate` listens to `AuthService.authStateChanges`. This is a Firebase `Stream<User?>`: when it emits a user, the gate shows `DashboardScreen`; when it emits `null`, it shows `LoginScreen`.

The login form is implemented by `LoginScreen`. When **Sign in** is tapped, `_login()` first asks the `Form` to run its validators. `_validateEmail()` trims the email and checks that it resembles an email address. The password validator rejects an empty password. Only after validation does `_login()` invoke `_run()`, which sets the loading state, calls `AuthService.signIn()`, catches Firebase errors, and clears the loading state in `finally`.

`AuthService.signIn()` calls Firebase Authentication's `signInWithEmailAndPassword()`. The screen does not manually navigate to Dashboard after success. Firebase changes its auth stream, and `AuthGate` rebuilds to show the correct screen. This is similar to a frontend reacting to an identity/session state store.

```dart
if (!_formKey.currentState!.validate()) return;
await _run(() => widget.authService.signIn(
  email: _email.text, password: _password.text));
```

The registration screen follows the same structure. `RegisterScreen._register()` runs form validation before calling `AuthService.register()`. It requires a non-empty name, a valid-looking email, a password of at least six characters, and a confirmation equal to the password. The service calls Firebase's account-creation method, then sets the Firebase user's display name. Google registration and sign-in use the same Google button; `AuthService.signInWithGoogle()` obtains a Google ID token and exchanges it for a Firebase credential.

The **Forgot password?** link opens `ForgotPasswordScreen`. Its `_send()` method validates the email and calls `AuthService.sendPasswordReset()`, which asks Firebase to email a reset link. Firebase error codes are translated into readable messages by `authErrorMessage()` in `features/auth/services/auth_service.dart`.

Firebase Authentication stores identity and sign-in state. It does not write money, task, or journal information to Firebase. Those records stay in SQLite unless the user manually runs the Google Drive backup.

### Dashboard and navigation

The module cards and their navigation callbacks are in `lib/features/dashboard/dashboard_screen.dart`.

`DashboardScreen` is the first feature screen after authentication. Each module card is a Flutter widget with an `onTap` callback. That callback uses `Navigator.push()` to place a new screen on the navigation stack. The Android back gesture or app bar back button pops the current screen and reveals the previous route. This is roughly equivalent to client-side routing, but each route is a widget tree rather than a browser page.

Tapping **Money Lent & Borrowed** opens `OverviewScreen`. **Password Manager** opens `PasswordManagerScreen`. **To-Do List** opens `TodoScreen`. **Daily Journal** opens `DailyJournalScreen`. The cloud icon in the Dashboard app bar opens `BackupRestoreScreen`. **Finance Tracker** is currently a display-only “coming soon” card; it has no working screen or database operations yet.

For example, the Journal route is created as a widget when the card is tapped:

```dart
Navigator.of(context).push(
  MaterialPageRoute(builder: (_) => const DailyJournalScreen()),
);
```

The `context` is Flutter's handle to the current location in the widget tree. `Navigator.of(context)` finds the nearest navigation stack. `MaterialPageRoute` defines the page transition and the widget to build for the new screen.

### Money Lent & Borrowed: from entry form to a person's balance

The primary files are `lib/features/money_management/screens/overview_screen.dart`, `person_details_screen.dart`, `transaction_form_screen.dart`, `transaction_details_screen.dart`, `payment_form_screen.dart`, and `payment_history_screen.dart`. Shared money state and calculations are in `lib/app/app_provider.dart`; SQL is in `lib/core/database/app_database.dart`.

The money module has several screens: `OverviewScreen`, `PersonDetailsScreen`, `TransactionFormScreen`, `TransactionDetailsScreen`, `PaymentFormScreen`, and `PaymentHistoryScreen`. The main flow is overview -> person -> individual transaction -> payment or payment history.

`OverviewScreen` uses `context.watch<AppProvider>()`. That subscribes the widget to provider changes so it rebuilds when the provider calls `notifyListeners()`. The screen does not build summaries by querying SQLite itself. `AppProvider` has the current transaction list in memory and derives the list of people and total balances from it. A pull-to-refresh calls `AppProvider.load()` to re-read the data.

Tapping **Add entry** on the overview opens `TransactionFormScreen`. Tapping a known person's name suggestion fills the same form with that person. Suggestions come from `AppProvider.peopleNames`; `RawAutocomplete.optionsBuilder` matches the typed text without regard to letter case and displays up to six results. A new name can also be entered; choosing an existing person is optional.

The form asks who, whether the user lent or borrowed, amount, transaction date, optional expected return date, and optional description. Its validators reject an empty person name and an amount that does not parse as positive rupees with at most two decimal places. `parseMoney()` in `core/utils/money_format.dart` converts the amount to integer paise. For example, `4000.50` becomes `400050`. If an expected date is set before the transaction date, `_save()` shows an error and does not write the entry. When editing an existing transaction, the amount cannot be reduced below payments already recorded. The transaction type is locked when payments exist because changing direction would alter what those payments mean.

After validation, `TransactionFormScreen._save()` decides whether this is a new or existing transaction. New entries call `AppProvider.addTransaction()`; edits call `AppProvider.updateTransaction()`. The provider forwards the request to `AppDatabase`, then calls `load()`. `load()` replaces the in-memory transaction list and calls `notifyListeners()`, so the overview and person pages display the updated values.

```dart
await _database.addTransaction(
  personName: name.trim(), type: type, amountPaise: amountPaise,
  transactionDate: transactionDate);
```

Inside `AppDatabase.addTransaction()`, a SQLite transaction first looks for a person with a case-insensitive name match. It reuses that person's ID or inserts a new `people` row. It then inserts the `money_transactions` row with the person ID, direction, amount in paise, dates, description, and timestamps. Grouping these writes in one SQLite transaction prevents a half-saved person or transaction if an operation fails.

`PersonSummary` groups all transactions for one person. Money lent adds to the amount that person owes the user; money borrowed adds to the amount the user owes that person. The two directions offset in the net balance. Payments reduce the remaining amount of an individual transaction; the original transactions remain in history.

Tapping a person on the overview opens `PersonDetailsScreen`. That screen reads the derived person summary from `AppProvider` and requests the full activity stream with `AppProvider.personHistory()`. `AppDatabase.getPersonHistory()` combines transaction and payment rows using a SQL `UNION ALL`, then sorts by event date. Tapping an activity opens `TransactionDetailsScreen` for its associated transaction ID. The details screen finds the transaction in the provider's loaded list.

From transaction details, the user can edit, delete, record money received or paid back, or open payment history. Delete requires confirmation because it also removes payment rows linked to that transaction. **Record payment** opens `PaymentFormScreen`; its amount validator requires a positive amount that is no greater than the displayed remaining balance. The screen then calls `AppProvider.addPayment()`.

The database repeats the key payment rule inside a SQLite transaction: it calculates the amount already paid and rejects a payment that is zero, negative, or larger than the remaining balance. It inserts the payment and updates the transaction timestamp atomically. This deeper check protects the stored data even if another screen or code path later calls the database without using the form validator. `PaymentHistoryScreen` uses `AppProvider.paymentsFor()` and `AppDatabase.getPayments()` to show those rows newest first.

### Password Manager: PIN, encryption, and credential records

The screen is `lib/features/password_manager/screens/password_manager_screen.dart`; encryption and vault rules are in `lib/features/password_manager/services/password_vault_service.dart`; a decrypted in-memory record is represented by `lib/features/password_manager/models/password_entry.dart`.

The first time the user opens Password Manager, `PasswordManagerScreen` checks whether vault settings exist. If not, it shows vault setup. `_createVault()` validates that the PIN contains exactly four digits and that the confirmation matches. It calls `PasswordVaultService.createVault()`, which creates a random salt, derives a cryptographic key from the PIN, encrypts a known verification string, and stores the salt and verifier in `password_vault_settings`. The PIN itself is not saved.

On later visits, `_unlockVault()` sends the PIN to `PasswordVaultService.unlock()`. The service loads the salt and verifier, derives the key again, and tries to decrypt and verify the known string. If that succeeds, the key stays in memory and the screen loads saved entries. If it fails, the service rejects the PIN. The key is destroyed when the vault is locked, when the app goes into the background, or when the screen is disposed.

Tapping **Add password** calls `_openNewEntry()`, which clears the form controllers and changes the screen state to the form page. Selecting a record and choosing edit calls `_editSelected()`, which populates those controllers. `_saveEntry()` requires a name/title and password; username, website, and notes are optional. It calls `PasswordVaultService.saveEntry()`. That method serializes the complete record to JSON, encrypts it with AES-GCM using the unlocked key, and passes only the ciphertext to `AppDatabase.saveEncryptedPasswordEntry()`.

```dart
final payload = jsonEncode({'title': title, 'password': password});
final encrypted = await _encryptText(payload, _requireKey());
await _database.saveEncryptedPasswordEntry(encryptedPayload: encrypted);
```

When loading the vault, `PasswordVaultService.getEntries()` fetches ciphertext rows and decrypts each payload before returning `PasswordEntry` objects to the screen. The database stores record IDs and timestamps outside the encrypted payload, but the credential fields are encrypted. The password generator uses secure random values. Copying a password puts it on the clipboard temporarily; the screen attempts to clear that clipboard value after 30 seconds if it has not been replaced.

The reset-vault action requires confirmation. It deletes vault settings and password entries. Journal entries use the same PIN-derived key, so their saved ciphertext will no longer decrypt if the vault is reset and recreated with a new PIN/key. Money records are not deleted. This is why the reset confirmation warns that encrypted journal text also becomes unreadable.

### To-Do List: task records and Android reminders

The task UI and form dialog are in `lib/features/todo/screens/todo_screen.dart`. The task data object is `lib/features/todo/models/todo_task.dart`; Android notification scheduling and notification-tap routing are in `lib/features/todo/services/todo_notification_service.dart`.

`TodoScreen.initState()` calls `_loadTasks()`. That method reads `todo_tasks` through `AppDatabase.getTodoTasks()` and then asks `TodoNotificationService.reconcile()` to match the stored tasks with scheduled notifications. The screen displays Active, Today, Upcoming, and Done filters. These filters operate on the in-memory task list; selecting one changes local widget state, not the database.

Tapping **Add task** or an existing task opens `_TaskFormDialog` through `_showTaskForm()`. The form collects a required task name, optional notes, priority, and optional due date/time. `_save()` trims the name and rejects it if empty. The task name is limited to 100 characters and notes to 300 characters. There is no separate “remind me” checkbox: setting a due date/time is what enables a reminder for a future deadline.

When the form returns a `TodoTask`, `_showTaskForm()` checks whether the due time is in the future. If it is, the app requests Android notification permission and, where needed, exact-alarm permission. Permission is controlled by Android and may be denied in system settings. The task itself is then saved through `AppDatabase.saveTodoTask()`. The database returns its row ID; the ID is also used as the notification ID and payload. `TodoNotificationService.schedule()` creates a local notification at the selected time. It does not contact a MyLife backend or Firebase.

```dart
if (persisted.reminderEnabled) {
  final exact = await _notifications.schedule(persisted);
  if (!exact) reminderMessage = 'Reminder may arrive a little late.';
}
```

`persisted` is the task object rebuilt immediately after SQLite returns its row ID. The notification uses that ID as its Android notification identifier and tap payload, so the notification can reopen the matching task.
(The actual screen constructs the persisted `TodoTask` after the database returns the ID; the short example above illustrates why the row ID is needed by the notification scheduler.)

Completing a task updates its `completed` field in SQLite and cancels its reminder. Deleting a task asks for confirmation, cancels its notification, deletes the row, and reloads the list. Tapping a notification sends its task ID as a payload. `TodoNotificationService._onNotificationTap()` opens `TodoScreen(openTaskId: id)`, which loads the saved tasks and opens the matching task form. On restore, the app reconciles notifications because scheduled OS notifications are not part of a SQLite backup.

### Daily Journal: same vault and encrypted text

The Journal UI, PIN gate, editor, and search are all in `lib/features/diary/screens/daily_journal_screen.dart`. `lib/features/diary/models/journal_entry.dart` represents a row read from SQLite. The shared encryption implementation is in the Password Manager's `PasswordVaultService`.

`DailyJournalScreen` first calls `_checkVault()`. If Password Manager has not been set up, it offers a button to open `PasswordManagerScreen` so the user can create the shared vault. Otherwise, the Journal displays a PIN prompt. Its numeric field starts unlocking automatically when four digits have been typed. `_unlockJournal()` asks the same `PasswordVaultService` implementation to verify the PIN and derive the same key from the vault settings.

After unlock, `_loadEntries()` calls `AppDatabase.getJournalEntries()`, which returns rows sorted by `entry_date DESC, id DESC`. It then decrypts each row's content with the vault service. Older installations may have journal entries saved as plain text before encryption was added. For each such row, `_loadEntries()` encrypts the existing text and updates that row while preserving its ID and entry date. The app keeps decrypted entries in the screen's memory only while the Journal is unlocked.

Search filters that in-memory list by entry text. Each card shows the entry date and emphasizes the first seven words as a preview; this is only a visual preview, not a separate title field. Tapping **New entry** or tapping an existing card calls `_editEntry()`, which opens `_JournalEntryDialog`. The dialog lets the user choose a date and write up to 5,000 characters; a blank entry cannot be saved. Existing-entry mode includes Previous and Next buttons. `_showEntry()` captures the current draft before switching to another entry, and the Save button returns the visited drafts to `_editEntry()`. Cancel closes the dialog without writing those drafts.

The screen encrypts each saved draft before calling `AppDatabase.saveJournalEntry()`. The database stores the date separately in a sortable `YYYY-MM-DD` value and stores the encrypted content in the `content` column. Therefore the journal text is encrypted at rest, but dates and SQLite row metadata are still visible in a database backup. Delete asks for confirmation and removes that entry's row. Tapping the lock icon or sending the app to the background calls `_lockJournal()`, clears decrypted entries from screen state, and destroys the in-memory key.

```dart
final ciphertext = await _vault.encryptJournalContent(draft.content);
await _database.saveJournalEntry(
  id: draft.id, entryDate: draft.date, content: ciphertext);
```

The display format uses the full month name, such as `10 September 2024`; that is presentation formatting only. It does not change the date stored in SQLite or the order used to retrieve rows.

### Backup & Restore: copying the local database through Drive

The screen is `lib/features/backup_restore/screens/backup_restore_screen.dart`. `lib/features/backup_restore/services/backup_service.dart` coordinates snapshot/restore operations, and `google_drive_service.dart` handles Google sign-in authorization plus Drive API requests. SQLite snapshot and replacement code live in `lib/core/database/app_database.dart`.

`BackupRestoreScreen.initState()` tries to restore an existing Google Drive authorization and, if available, loads the latest backup metadata. This is only a status lookup; opening the page does not create or download a backup. If no session is available, **Connect Google Drive** calls `_connectDrive()`.

`_connectDrive()` requires a signed-in Firebase user with an email. `GoogleDriveService.connect()` opens the Google account/authorization flow, then compares the chosen Drive email with the Firebase account email. If they do not match, it clears that Google sign-in selection and reports the mismatch. The app requests the restricted `drive.file` scope, which lets it manage app-selected files rather than freely scanning all Drive files. The Drive session is separate from the Firebase login session.

When **Back up now** is tapped, `_createBackup()` requires a Drive session and calls `BackupService.createBackup()`. The service asks `AppDatabase.createConsistentSnapshot()` to checkpoint SQLite's write-ahead log, close the live connection, and read a consistent copy of `mylife.db`, then reopens the database. `GoogleDriveService.uploadBackup()` uploads that byte snapshot as MyLife's backup file in Drive, creating or updating the app's file. The UI displays progress and a success or readable error message.

```dart
final snapshot = await AppDatabase.instance.createConsistentSnapshot();
final metadata = await _drive.uploadBackup(session, snapshot);
return metadata;
```

Restore is intentionally a different path because it replaces the current device's local records. `_restoreBackup()` asks the user to confirm before downloading. `BackupService.restoreBackup()` downloads the bytes, then `AppDatabase.restoreFromBackup()` writes them to a staging file, opens the staged SQLite database, checks its integrity, schema version, required tables, and foreign keys, and only then swaps it into place. A temporary safety copy of the old database lets the app recover if validation or the swap fails. The provider reloads transaction data, and the To-Do notification service reconciles reminders against the restored tasks.

The database snapshot is not encrypted as a whole before it reaches Drive. The Password Manager payloads and Journal text are encrypted inside SQLite, but finance records, task descriptions, dates, and other database values remain readable to someone who can access the backup file. Backup is manual; signing in on another phone does not automatically sync SQLite records. Disconnecting Drive revokes this app's Drive authorization on the device but does not delete the backup file or sign the user out of Firebase.

### How to trace a feature yourself

When reading a new screen, start at its `onPressed`, `onTap`, `onChanged`, or `onSubmitted` callback. Follow the callback into its handler, then search for the method that the handler awaits. Continue into that provider/service and then into the relevant method in `AppDatabase`. For UI state, look for `setState()` or `notifyListeners()`. For validation, search the form field's `validator`, input formatter, or the first lines of the submit handler. For persistence, search `insert`, `update`, `delete`, or the feature's database wrapper.

For example, to understand a money entry, trace `TransactionFormScreen` -> `_save()` -> `AppProvider.addTransaction()` -> `AppDatabase.addTransaction()` -> SQLite's `people` and `money_transactions` tables. To understand a task reminder, trace `_TaskFormDialog._save()` -> `TodoScreen._showTaskForm()` -> `AppDatabase.saveTodoTask()` -> `TodoNotificationService.schedule()` -> Android's notification scheduler. This reading approach works for most Flutter apps and lets you use your existing knowledge of UI events, validation, services, and databases without relearning general programming concepts.
