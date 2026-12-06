# FlexiTrack — Complete App Flow & Technical Architecture

This document outlines the user workflows, navigation architectures, data flows, and services of **FlexiTrack** (`v2.0.0+33`). It serves as the authoritative technical reference for developers, designers, and AI coding assistants.

---

## 1. Startup & Authentication Flow

When the user launches FlexiTrack, `lib/main.dart` initializes all core background subsystems before mounting the UI tree:

```mermaid
graph TD
    A[App Launch: main] --> B[Initialize Widgets & Clear Stale Workmanager Tasks]
    B --> C[Initialize AdMob & Supabase Client]
    C --> D[Initialize NotificationService & RevenueCat PurchasesService]
    D --> E[Check Auth State & Init AppState Provider]
    E --> F[Check Terms Acceptance: legal_accepted]
    F -->|Not Accepted| G[Show Privacy & Legal Terms Dialog]
    F -->|Accepted| H[Check User Name Prompt: has_prompted_user_name]
    H -->|Missing / Default| I[Show Welcome Name Prompt Dialog]
    H -->|Complete| J[Check Initial Theme Choice: has_chosen_initial_theme]
    J -->|Not Chosen| K[Show Theme Selection Dialog with Live Preview]
    J -->|Chosen| L[Check First Launch Onboarding: is_first_launch]
    L -->|First Launch| M[Launch Onboarding Showcase Tour]
    L -->|Returning| N[Load Main Dashboard Layout]
```

### Key Initialization & Startup Workflows:
1. **Terms of Service & Privacy Acceptance:** Reads `legal_accepted` from `SharedPreferences`. If missing or `false`, presents `PrivacyPolicyScreen` (or dialog), preventing further app interaction until accepted.
2. **User Display Name Prompt:** Detects if the current user name is unset or default (`'Guest User'`, `'Guest'`, or starting with `'User'`). Prompts the user to set a friendly display name.
3. **Theme Selection Dialog:** Presents an interactive modal offering 4 visual styles (**System Default**, **Light**, **Dark**, and **Blossom Pink 🌸**). Live background updates occur immediately upon selecting an option.
4. **Onboarding Showcase Tour:** On initial launch (`is_first_launch`), triggers `OnboardingScreen` providing a guided tour of key app tabs and feature cards.
5. **Deep Link Handling & Password Recovery:** Listens via `AppLinks` to custom URL schemes (`flexitrack://reset-password`). When triggered by a Supabase password recovery email, automatically navigates to `UpdatePasswordScreen`.
6. **Database Routing:** Uses a hybrid architecture (`lib/services/database_service.dart`). Unauthenticated users run strictly local on SQLite (`LocalDatabaseService`). Authenticated users push offline data up to cloud and merge cloud records locally (`SupabaseDatabaseService` via `SyncEngine`).
7. **Telemetry Pulse & Remote Broadcasts:** Triggers `TelemetryService.triggerDailyPulse()` to register active usage, and initializes `RemoteBroadcastService` to listen for administrative announcement popups/banners.

---

## 2. Main Navigation Structure & Screen Breakdown

FlexiTrack features a bottom navigation bar (`MainLayout` in `lib/main.dart`) giving quick access to primary tabs, along with secondary screens pushable onto the stack:

### 🏠 A. Home Screen (`lib/screens/home_screen.dart`)
* **Description:** The central dashboard rendering user stats, active categories, and tracker cards.
* **Components:**
  * **Summary Card (`HomeSummaryCard`):** Displays total entries logged, active streak counter, top habit/metric tracker, and weekly progress visualizer.
  * **Gamified Progress Card (`GamifiedProgressCard`):** Renders interactive habit progress rings for Core trackers.
  * **Category Filter Bar:** Allows filtering trackers by custom user categories (with creation via `CreateCategoryBottomSheet`).
  * **Tracker List (`SwipeableTrackerCard`):** Interactive card displaying current streak, target completion, last logged date, and swipe actions (favorite, archive, edit, delete).
  * **Blossom Sakura Background (`SakuraBackground`):** Rendered behind all widgets when Blossom Pink theme is active, featuring custom painted cherry blossom flowers and falling petals.
* **Flows:**
  * **Add Tracker:** Tapping the Floating Action Button (`+`) opens `CreateTrackerScreen`.
  * **Launch AI Copilot:** Opens `AgentCopilotScreen` for conversational habit coaching and multi-tracker generation.
  * **View Tracker Details:** Tapping any tracker card navigates to `TrackerViewScreen`.

### 👤 B. Profile Screen (`lib/screens/profile_screen.dart`)
* **Description:** Gamified user hub tracking levels, coins, trophies, streak records, and avatar customization.
* **Components:**
  * **Avatar Studio (`CustomAvatarRenderer`):** 9-Layer depth system layering DiceBear Avataaars base with custom 280×280 SVG shop items. Allows live preview, color selections, and custom photo picking with immediate local and cloud persistence.
  * **Stat Bar:** Displays current Coin balance, Trophy count, and total logging streak.
  * **Galaxy / Blossom Quest View (`GalaxyQuestView`):** Edge-to-edge visual progression map displaying unlocked level rewards, milestone achievements, and coin bonuses.
* **Flows:**
  * **Avatar Customization:** Tapping "Customize Avatar" opens the Avatar Studio, allowing users to equip hairstyles, tops, accessories, and colors.
  * **Auth Switcher:** Tapping the Auth button opens `LoginScreen` for guest accounts to sign up/in, or prompts for secure logout via `AuthService`.

### 📊 C. Analysis Screen (`lib/screens/analysis_screen.dart`)
* **Description:** AI-powered insights engine analyzing habit correlations, numeric trends, daily summaries, and metric logs.
* **Components:**
  * **Variable Selector:** Multi-select choice chips covering numerical sliders, boolean checkboxes, and time duration fields across all trackers.
  * **Time Window Filter:** Allows filtering data across 7-day, 30-day, 90-day, or all-time windows.
  * **Daily Report Button:** Ad-gated action triggering an instant AI summary of the day's logs and personalized suggestions.
  * **AI Markdown Viewer:** Renders structured AI insights reports using `flutter_markdown`.
  * **Analysis History Modal (`AnalysisHistoryModal`):** View past generated correlation reports.
* **Flows:**
  * **Generate Insights:** Sends formatted entry histories to `AIService`. Free tier users get 5 reports per month (supported by Rewarded Ads), while Pro subscribers enjoy unlimited instant report generation.
  * **On-Device File Export & Brain Sync:** Reports are saved as physical `.md` and `.json` files via `AnalysisFileService` (`flexitrack_analyses/`) and synced into `AgentMemoryService`.

### ⚙️ D. Settings Screen (`lib/screens/settings_screen.dart`)
* **Description:** Preferences, notifications, cloud sync, feedback, theme customization, account deletion, and account subscription management.
* **Flows:**
  * **Active Theme Switcher:** Select between System Default, Light, Dark, and Blossom Pink 🌸.
  * **Notification Scheduler:** View active pings via `ActiveNotificationsModal` or jump to `NotificationBuilderScreen`.
  * **Cloud Sync & Backup:** Manually trigger `SyncEngine` backup to Supabase.
  * **In-App Feedback:** Opens `FeedbackModal` to submit comments, bug reports, and suggestions directly to Supabase (`FeedbackService`).
  * **Account & Privacy:** Permanent account deletion (`AuthService.deleteAccountAndData`) wiping both cloud profile/trackers and local SQLite database.
  * **Pro Subscription (`SubscriptionPage`):** Opens native RevenueCat paywall under the `"pro"` entitlement.
  * **Admin Broadcast Portal:** Visible to admin users, launching `AdminBroadcastScreen`.

---

## 3. Secondary & Specialized Screens

1. **`AgentCopilotScreen` (`lib/screens/agent_copilot_screen.dart`):** Conversational AI copilot chat interface. Facilitates interactive habit architecting, asks 2-turn adaptive questions for personalized goals, extracts facts to long-term memory (`AgentMemoryService`), presents pre-build customization with bubbly category selection, and provides a 1-ad batch unlock for free users.
2. **`CreateTrackerScreen` (`lib/screens/create_tracker_screen.dart`):** Custom tracker builder. Supports fields (Number Slider, Checkbox, Text, Duration, Rating, Dropdown/Choice), unit labels, custom colors, category picker, reminder pings, and interactive pre-built template examples.
3. **`TrackerViewScreen` (`lib/screens/tracker_view_screen.dart`):** Single tracker detailed view featuring FL Chart line/bar visualization, custom log entry modal, entry history, goal configuration sheet (`GoalConfigureSheet`), trophy unlock confetti animations (`confetti`), and direct access to `SchemaEditorScreen`.
4. **`SchemaEditorScreen` (`lib/screens/schema_editor_screen.dart`):** Dynamic schema management allowing users to add/remove/reorder fields of an existing tracker while preserving historical log entries.
5. **`LogHistoryScreen` (`lib/screens/log_history_screen.dart`):** Comprehensive log history manager with search, date range filtering, and entry edit/delete actions.
6. **`NotificationBuilderScreen` (`lib/screens/notification_builder_screen.dart`):** Advanced reminder scheduler for setting up recurring or one-shot notification pings tied to specific trackers.
7. **`TrophyAnalyticsScreen` (`lib/screens/trophy_analytics_screen.dart`):** Achievement analytics dashboard breaking down earned trophies, completed goals, and milestone statistics.
8. **`OnboardingScreen` (`lib/screens/onboarding_screen.dart`):** Guided tutorial tour introducing new users to the app layout, tracker creation, AI analysis, and the Avatar Studio.
9. **`LoginScreen` (`lib/screens/login_screen.dart`):** Supabase authentication portal supporting Email/Password sign-up (with duplicate username pre-validation) and Google Sign-In (OAuth SHA-1 release key support).
10. **`UpdatePasswordScreen` (`lib/screens/update_password_screen.dart`):** Deep-linked password recovery screen triggered by `flexitrack://reset-password`.
11. **`AdminBroadcastScreen` (`lib/screens/admin_broadcast_screen.dart`):** Superadmin portal for creating and broadcasting system alerts, news popups, banner messages, and target audience notifications with real-time view/click CTR metrics.
12. **`PrivacyPolicyScreen` (`lib/screens/privacy_policy_screen.dart`):** Legal terms of service and privacy policy viewer and agreement screen.
13. **`SubscriptionPage` (`lib/screens/subscription_page.dart`):** Premium subscription presentation with feature matrix and direct Pro upgrade trigger.

---

## 4. Centralized Core Services

| Service Name | Primary File | Key Responsibility |
| :--- | :--- | :--- |
| **`AgentService`** | `lib/services/agent_service.dart` | Formulates conversational prompt context (35+ SQLite log entries, streaks, goals, memory facts), orchestrates multi-turn discovery, and parses `AgentActionPlan`. |
| **`AgentExecutor`** | `lib/services/agent_executor.dart` | Executes `AgentActionPlan` components: resolves/provisions categories with icons & colors, batch creates trackers, sets routines, configures goals, and records check-in entries. |
| **`AgentMemoryService`** | `lib/services/agent_memory_service.dart` | Manages episodic personal fact memories in local SQLite `agent_memories` table, bi-directionally synchronized with Supabase cloud. |
| **`AnalysisFileService`**| `lib/services/analysis_file_service.dart` | Manages physical export and persistence of analysis reports as `.md` and `.json` files in device storage (`flexitrack_analyses/`). |
| **`AuthService`** | `lib/services/auth_service.dart` | Handles sign-out, permanent account & data deletion (wiping SQLite, preferences, alarms, cloud data), anonymous re-authentication, and native Google OAuth authentication. |
| **`BaseDatabaseService`** | `lib/services/base_database_service.dart` | Abstract contract defining database operations for local and cloud data sources. |
| **`DatabaseService`** | `lib/services/database_service.dart` | Unified database proxy switching dynamically between local SQLite (`LocalDatabaseService`) and cloud Supabase (`SupabaseDatabaseService`). |
| **`LocalDatabaseService`** | `lib/services/local_database_service.dart` | SQLite database manager (`sqflite`) handling tables, foreign keys, migrations, and local CRUD. |
| **`SupabaseDatabaseService`**| `lib/services/supabase_database_service.dart` | Supabase REST and real-time database manager. |
| **`SyncEngine`** | `lib/services/sync_engine.dart` | Bi-directional cloud-local sync engine. Pushes local orphan data UP on login/upgrade and pulls cloud data DOWN into SQLite. Manages tombstone deletion cleanup. |
| **`AIService`** | `lib/services/ai_service.dart` | Formats multi-tracker log histories and interfaces with Supabase AI Edge Functions (Gemini / OpenAI) to return formatted markdown correlation reports. |
| **`MonetizationService`** | `lib/services/monetization_service.dart` | Enforces free tier limits (maximum 7 active trackers, ad-supported bonus tracker slots) and provides Pro entitlement status proxies. |
| **`PurchasesService`** | `lib/services/purchases_service.dart` | Interfaces with RevenueCat SDK (`purchases_flutter` / `purchases_ui_flutter`) for subscription status checks, restoring purchases, over-the-air paywalls, and syncing Pro status to Supabase. |
| **`AdService`** | `lib/services/ad_service.dart` | Manages Google Mobile Ads SDK rewarded video ad loading, display, and callback handling for extra tracker slot unlocks. |
| **`ShopService`** | `lib/services/shop_service.dart` | Manages coin purchases of avatar cosmetics and server-driven shop catalog items from Supabase `shop_items` table. |
| **`NotificationService`** | `lib/services/notification_service.dart` | Schedules and cancels local alarms using `flutter_local_notifications`. Handles notification tap redirects to specific tracker screens. |
| **`RemoteBroadcastService`** | `lib/services/remote_broadcast_service.dart` | Real-time Supabase channel listener for `system_broadcasts`. Renders targeted popups, banners, and alert bars, and updates impression/click metrics. |
| **`TelemetryService`** | `lib/services/telemetry_service.dart` | Logs anonymous daily active user telemetry, feature engagement metrics, and conversion funnel events. |
| **`FeedbackService`** | `lib/services/feedback_service.dart` | Formats and submits user feedback to the Supabase `app_feedback` table with app version and device metadata. |
| **`NavigationService`** | `lib/services/navigation_service.dart` | Provides global navigator key for context-free route management and dialog presentations. |