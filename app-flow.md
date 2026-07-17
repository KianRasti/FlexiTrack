# FlexiTrack — Complete App Flow & Technical Architecture

This document outlines the detailed user workflows, page architectures, data flows, and services of the **FlexiTrack** application. It serves as the authoritative guide for designing and implementing the app's help tour guide and onboarding overlay.

---

## 1. Startup & Authentication Flow

When the user launches the application, the app executes the initialization sequence in `lib/main.dart`:

```mermaid
graph TD
    A[App Launch: main] --> B[Initialize Widgets & Workmanager]
    B --> C[Initialize AdMob & Supabase]
    C --> D[Initialize NotificationService & PurchasesService]
    D --> E[Check Auth State]
    E -->|Anonymous / No User| F[Sign in Anonymously + Stay Local]
    E -->|Signed-in User| G[Set DB to Supabase + Sync local data]
    F & G --> H[Check terms acceptance: legal_accepted]
    H -->|Not Accepted| I[Show Welcome Modal: Agree Terms]
    H -->|Accepted| J[Load Home Layout]
```

### Key Workflows:
*   **Terms of Service & Privacy Acceptance:** The app reads the metadata key `legal_accepted` from the database. If not `'true'`, it shows an un-dismissible pop-up window. Once accepted, it writes `'true'` using `DatabaseService.instance.setMetadata('legal_accepted', 'true')` (which falls back to local storage) and opens the dashboard.
*   **Database Routing:** The app runs on a "hybrid database" architecture (`lib/services/database_service.dart`). Guests stay strictly local (using SQLite). Signed-in users get cloud synchronization (using Supabase).

---

## 2. Main Page Structure & Workflows

FlexiTrack uses a `BottomNavigationBar` inside `MainLayout` (`lib/main.dart`) to navigate between four primary dashboard screens:

### 🏠 A. Home Screen (`lib/screens/home_screen.dart`)
*   **Description:** The dashboard showing overall statistics (Total Entries, Active Streak, and Trackers count) followed by a visual list of your active trackers.
*   **Flows:**
    1.  **Add Tracker:** Tapping the Floating Action Button (`+`) opens the **Create Tracker Screen**.
    2.  **View Tracker:** Tapping any tracker card pushes the **Tracker View Screen** onto the navigation stack.
    3.  **Showcase Tour:** If the app is opened for the first time, it triggers a step-by-step tour spotlighting the stats, the list, and the add button.

### 👤 B. Profile Screen (`lib/screens/profile_screen.dart`)
*   **Description:** Displays user stats (streak details, tracker analytics) and handles user display properties.
*   **Flows:**
    1.  **Profile Customization:** Users can edit their `Display Name` (their username) and change their profile avatar (rendered dynamically from DiceBear).
    2.  **Auth State Action:** If guest, shows a prompt to register/login. If logged in, shows account details and a logout button.

### 📊 C. Analysis Screen (`lib/screens/analysis_screen.dart`)
*   **Description:** Provides cross-tracker correlations and trends using AI.
*   **Flows:**
    1.  **Correlations Plotting:** Lists plottable variables (numerical sliders, boolean checkboxes, and time durations) that have logs available.
    2.  **AI Insights Report:** Triggers the AI analysis engine. Free users can request up to 5 analysis reports per month (ad-supported), while Pro users get unlimited, instant reports.

### ⚙️ D. Settings Screen (`lib/screens/settings_screen.dart`)
*   **Description:** General preferences, notification scheduler, backup sync, legal terms, and billing.
*   **Flows:**
    1.  **Notification Cleanup:** Users can erase scheduled notification pings or clear local schedules via the "Erase All Schedules Data" setting.
    2.  **Order Sync / Restore:** Allows signed-in users to sync their purchases history to restore Pro access.
    3.  **Pro Management:** Triggers the native RevenueCat paywall under the `"pro"` offering.

---

## 3. Core Engine Services

FlexiTrack runs on a collection of centralized, decoupled services:

### 💰 A. Monetization Service (`lib/services/monetization_service.dart`)
*   **Free Tier Limits:** Non-Pro users can create up to **7 active trackers**. 
*   **Creation Gate:** Free users must watch a Rewarded Ad to create any new tracker. If they delete a tracker, a slot is freed.
*   **Pro Tier Bypass:** Pro users bypass all ads and limits.

### 💳 B. Purchases Service (`lib/services/purchases_service.dart`)
*   **RevenueCat Integration:** Handles subscription entitlement checks (`pro` entitlement) and displays over-the-air native paywalls designed in the RevenueCat dashboard.

### 📢 C. Ad Service (`lib/services/ad_service.dart`)
*   **Google Mobile Ads SDK:** Manages loading and displaying production Rewarded Ads. Triggers callbacks to grant tracker slot permissions.

### 🔔 D. Notification Service (`lib/services/notification_service.dart`)
*   **Local Notifications:** Schedules and cancels local notification alarms using `flutter_local_notifications`. Uses the `app_icon` drawable resource to display alerts.
*   **Sign-Out Cleanup:** Automatically cancels and deletes all active local notification pings on user logout.