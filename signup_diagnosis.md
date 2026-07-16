# FlexiTrack — Authentication & Signup Diagnostic Report

This report outlines the root causes of the signup and Google login failures in the release version of **FlexiTrack** and provides step-by-step instructions to fix them.

---

## 🔍 Diagnosis Overview

We connected directly to your **Supabase Project (`xpcrkseelgwcbfqzkjzm`)** and retrieved database schemas, constraints, and audit logs. Here is what we uncovered:

### 1. Google Sign-In Fails in Release Mode (Keystore SHA-1 Mismatch)
*   **The Issue:** Google Sign-in works on debug builds but fails instantly in release mode.
*   **The Cause:** Google OAuth matches the signature of the running app against registered Client IDs. When compiling in release mode, the app is signed with your production keystore (`flexitrack.jks`) or re-signed by Google Play App Signing.
*   **The Fix:** You must generate the SHA-1 fingerprints for your release keys and register them as **Android Client IDs** in Google Cloud Console.

### 2. Email Sign-Up Fails with 422 Error (Unprocessable Entity)
The Supabase auth logs show `/signup` requests failing with **status code 422**. This is triggered by one of three things:
*   **A. Unique Username Conflicts:** The public `profiles` table has a `UNIQUE(username)` constraint. If a user signs up with a username that is already taken, the Postgres trigger (`handle_new_user`) fails and rolls back the transaction, returning a raw `422` error to the app.
*   **B. Email Confirmation is Enabled:** If "Confirm email" is turned on in Supabase, users are created as "unconfirmed" and cannot log in until they click the link in their email. If the default Supabase SMTP rate limit is reached or mail goes to spam, they are locked out.
*   **C. Signups are Closed:** If "Allow new users to sign up" was accidentally toggled off in the Supabase Dashboard, all `/signup` API calls are blocked.

---

## 🛠️ Step-by-Step Implementation Plan

### Step 1: Fix Google Sign-In in Release Mode (OAuth SHA-1 Fingerprints)
To allow Google Sign-in to authorize your production app, you need to register both the **local release key** and the **Google Play App Signing key**.

1.  **Get Local Release SHA-1:**
    Run this command in your terminal to inspect the `flexitrack.jks` keystore (password: `Kian!23456`):
    ```bash
    keytool -list -v -keystore android/app/flexitrack.jks -alias flexitrack
    ```
    Copy the **SHA-1** fingerprint from the output.
2.  **Get Google Play App Signing SHA-1:**
    *   Open your **Google Play Console**.
    *   Go to **Setup > App Integrity > App Signing**.
    *   Copy the **SHA-1 certificate fingerprint** under "App signing key certificate".
3.  **Add Fingerprints to Google Cloud:**
    *   Go to the [Google Cloud Console Credentials Page](https://console.cloud.google.com/apis/credentials).
    *   Select your project.
    *   Click **Create Credentials > OAuth client ID > Android**.
    *   Create two separate Android Client IDs:
        *   One with your local release SHA-1 (using package name `com.kitech.flexitrack`).
        *   One with your Google Play App Signing SHA-1 (using package name `com.kitech.flexitrack`).

---

### Step 2: Turn Off Email Confirmation in Supabase
This bypasses email verification and logs users in immediately upon signing up.

1.  Open the [Supabase Dashboard](https://supabase.com/dashboard).
2.  Navigate to **Authentication > Provider Settings > Email**.
3.  Toggle **Confirm email** to **OFF** (Disabled).
4.  Toggle **Allow new users to sign up** to **ON** (Enabled).
5.  Click **Save**.

---

### Step 3: Handle Username Duplication Gracefully
To prevent database trigger rollbacks (422) on duplicate usernames during email signup, we should query the `profiles` table to verify if the username is already taken *before* calling `signUp`.

We will update `lib/screens/login_screen.dart` to perform this check.