# FlexiTrack — Authentication & Signup Diagnostic Report

This report documents the diagnostic findings, resolution steps, and architecture for authentication, sign-up, Google OAuth, secure sign-out, and account deletion in **FlexiTrack** (`v1.0.0+31`).

---

## 🔍 Diagnosis Summary

Direct diagnostic inspection of the **Supabase Project (`xpcrkseelgwcbfqzkjzm`)** database schemas, RLS policies, constraints, and audit logs revealed two primary authentication failure modes and their implemented solutions:

### 1. Google Sign-In Release Mode Failure (SHA-1 Mismatch)
* **Symptom:** Google Sign-in operates correctly in debug builds but fails immediately in production release builds.
* **Root Cause:** Google OAuth checks the application package name (`com.kitech.flexitrack`) and the signing certificate SHA-1 fingerprint. Production builds are signed with the release keystore (`android/app/flexitrack.jks`) or Google Play App Signing certificates, which differ from the debug keystore.
* **Resolution:** Both the local release keystore SHA-1 and the Google Play App Signing SHA-1 are registered as **Android Client IDs** inside the Google Cloud Console.
* **Google Sign-In Pipeline (`AuthService`):** Implements `google_sign_in: ^7.2.0` with `signInWithIdToken` and automated profile backfilling ("Zombie Account Patch").

### 2. Email Sign-Up 422 Error (Unprocessable Entity)
* **Symptom:** Supabase `/signup` REST API calls return HTTP `422`.
* **Root Causes:**
  1. **Username Uniqueness Constraint:** The public `profiles` table enforces `UNIQUE(username)`. If a user selects an existing username during email registration, the database trigger (`handle_new_user`) throws an unhandled constraint exception that rolls back the transaction with HTTP 422.
  2. **Email Confirmation Enforcement:** If "Confirm email" is enabled in Supabase, newly registered users remain unconfirmed and cannot authenticate until verifying their email address.
  3. **Signup Toggle State:** If "Allow new users to sign up" is disabled in Supabase, signups are rejected.
* **Resolution:** Implemented client-side pre-flight duplicate username check in `lib/screens/login_screen.dart` querying `profiles` table before calling `signUp()`.

---

## 🛠️ Step-by-Step Resolution Guide

### Step 1: Register Release SHA-1 Fingerprints in Google Cloud Console

To allow Google Sign-in to authorize release builds:

1. **Extract Local Release Keystore SHA-1:**
   Execute in the terminal (Keystore: `android/app/flexitrack.jks`, alias: `flexitrack`):
   ```bash
   keytool -list -v -keystore android/app/flexitrack.jks -alias flexitrack
   ```
2. **Extract Google Play App Signing SHA-1:**
   * Open **Google Play Console** -> **Setup > App Integrity > App Signing**.
   * Copy the **SHA-1 certificate fingerprint** under "App signing key certificate".
3. **Register Android Client IDs:**
   * Open [Google Cloud Console Credentials](https://console.cloud.google.com/apis/credentials).
   * Click **Create Credentials > OAuth client ID > Android**.
   * Register two separate Android Client IDs for package `com.kitech.flexitrack`:
     - ID 1: Local Release SHA-1
     - ID 2: Google Play App Signing SHA-1

---

### Step 2: Configure Supabase Authentication Settings

1. Open [Supabase Dashboard](https://supabase.com/dashboard).
2. Go to **Authentication > Provider Settings > Email**.
3. Set **Confirm email** to **OFF** (Disabled) to allow immediate sign-in upon registration.
4. Ensure **Allow new users to sign up** is set to **ON** (Enabled).
5. Click **Save**.

---

### Step 3: Client-Side Pre-Flight Duplicate Username Check

To prevent raw 422 database rollbacks, `lib/screens/login_screen.dart` performs a pre-flight check against the `profiles` table prior to invoking `signUp()`:

```dart
final existing = await Supabase.instance.client
    .from('profiles')
    .select('username')
    .eq('username', username)
    .maybeSingle();

if (existing != null) {
  // Show user-friendly error: "Username is already taken. Please pick another."
  return;
}
```

---

## 🔐 Password Recovery, Sign-Out & Account Deletion

### Password Reset Deep Link:
* Scheme: `flexitrack://reset-password`
* Handler: Configured in `lib/main.dart` using `AppLinks` and observed via `AppState.passwordRecoveryPending`. Automatically displays `UpdatePasswordScreen` when triggered.

### Secure Sign-Out Protocol (`AuthService.signOutUser`):
1. Signs out of Supabase auth session.
2. Clears all SharedPreferences user state.
3. Wipes local SQLite database via `LocalDatabaseService.instance.wipeDatabase()`.
4. Cancels all scheduled OS alarms via `NotificationService().cancelAllNotifications()`.
5. Resets in-memory `AppState`.
6. Signs in anonymously to ensure seamless guest tracker functionality.

### Permanent Account & Data Deletion (`AuthService.deleteAccountAndData`):
1. Queries user's trackers and deletes cascade dependencies in Supabase (`entries`, `tracker_goals`, `tracker_achievements`, `trackers`, `user_purchases`, `profiles`).
2. Signs out and wipes all local device preferences, alarms, and SQLite tables.
3. Re-initializes clean anonymous session.