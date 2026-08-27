# 📋 FlexiTrack — Developer Handoff & Technical Architecture Guide

**FlexiTrack** (`v1.0.0+31`) is a production-ready, cross-platform Flutter application for personal data tracking, habit formation, AI multi-variable correlation insights, gamified achievement milestones, and custom avatar styling.

This document is the definitive technical architecture and handoff guide for engineering teams, maintainers, and AI coding assistants working on FlexiTrack.

---

## 1. Executive Summary & Core Value Proposition

FlexiTrack provides users with complete flexibility in designing custom data trackers (habits, health metrics, financial logs, productivity timers, mood ratings). Key architectural pillars and differentiators:

* **Hybrid Offline-First Sync:** Frictionless guest access backed by local SQLite (`sqflite`), with bi-directional cloud synchronization, user profile migration, and conflict-resolved tombstone propagation via Supabase upon sign-in.
* **AI-Powered Correlation Engine:** Multi-variable AI insights that detect non-obvious correlations between logged habits, metrics, and mood scores powered by Supabase Edge Functions (Gemini / OpenAI).
* **Interactive Guided Showcase Overlay:** Hand-drawn chalk arrows and spotlight cutout apertures (`SpotlightChalkOverlay`) pointing directly to real interactive controls across feature onboarding tours.
* **Avatar Studio & 9-Layer Custom Depth Engine:** Dynamic vector avatar customizer powered by DiceBear Avataaars base combined with zero or more custom 280×280 SVG shop items (`CustomAvatarRenderer`), with offline caching in `SharedPreferences` (`avatarState`) and cloud profile persistence.
* **Gamified Trophy Road & Quests:** Users earn Coins and Trophies by logging entries and completing target goals (`TrackerGoal`), unlocking avatar cosmetics and progressing along the animated Galaxy / Blossom Quest timeline (`GalaxyQuestView`).
* **Daily Quest Progress In-App Alerts:** Real-time feedback banners on entry save informing users of their active Quest advancement (`🚀 Quest Progress Advanced!` / `🦋 Blossom Quest Advanced!`).
* **Integrated Hybrid Monetization:** RevenueCat Pro Subscriptions (`purchases_flutter` / `purchases_ui_flutter` for unlimited trackers, unlimited AI reports, ad-free experience) combined with Google Mobile Ads (Rewarded Video slots for free users to unlock bonus trackers).
* **Curated Visual Aesthetics:** Support for 4 theme modes, including **Blossom Pink 🌸** featuring dynamic custom-painted background cherry blossoms and falling petals (`SakuraBackground`).
* **Complete Account & Privacy Lifecycle:** Comprehensive GDPR/CCPA-compliant account & data deletion engine (`AuthService.deleteAccountAndData`) cascading deletion through cloud tables and wiping local SQLite/preferences.
* **In-App User Feedback Engine:** Direct user feedback submission system (`FeedbackService` & `FeedbackModal`) transmitting structured reports to Supabase with app version and device metadata.

---

## 2. Technology Stack & Key Dependencies

| Domain | Technology / Package | Version | Purpose |
| :--- | :--- | :--- | :--- |
| **Framework** | Flutter / Dart SDK | `^3.11.0` | Cross-platform mobile runtime (Android / iOS) |
| **State Management** | Provider | `^6.1.5+1` | Global state container (`AppState`) |
| **Local Storage** | SQLite (`sqflite`) | `^2.4.2` | Offline-first relational database |
| **Secure Storage** | Flutter Secure Storage | `^10.0.0` | Encrypted local token / key storage |
| **Cloud Backend & Auth** | Supabase Flutter | `^2.4.0` | Cloud database, authentication, real-time, Edge Functions |
| **Google Sign-In** | Google Sign-In | `^7.2.0` | Native Google OAuth authentication with ID Token exchange |
| **Billing & Paywall** | RevenueCat | `^10.2.3` | Subscription entitlements (`pro`), paywall UI (`purchases_ui_flutter`) |
| **Ad Monetization** | Google Mobile Ads | `^7.0.0` | Production AdMob Rewarded Video Ads |
| **Data Visualization** | FL Chart | `^1.1.1` | Metric line, bar, and streak charts |
| **Vector Avatars** | DiceBear API / Flutter SVG | `^1.0.2` / `^2.2.3` | Dynamic vector avatar rendering & custom SVG overlay stack |
| **Celebrations** | Confetti | `^0.8.0` | Goal achievement & milestone confetti particle bursts |
| **Feature Tours** | ShowcaseView | `^5.0.1` | Step-by-step element highlighting & walkthroughs |
| **Deep Links** | App Links | `^6.4.0` | Custom URL scheme routing (`flexitrack://reset-password`) |
| **Local Reminders** | Flutter Local Notifications | `^21.0.0` | Device notification alarms & tap action routing |
| **Background Services** | Workmanager | `^0.9.0` | Background task dispatching |
| **Environment Secrets** | Envied | `^0.5.4+1` | Obfuscated compile-time environment configuration |

---

## 3. Directory Layout & Key File Responsibilities

```text
FlexiTrack/
├── assets/
│   ├── icons/icon.png                   # Launcher icon & splash asset
│   └── shop/cyber_visor_02.svg          # Custom SVG avatar shop accessories
├── env/
│   ├── env.dart                         # Envied interface definition
│   └── env.g.dart                       # Generated obfuscated env keys (Supabase, RevenueCat)
├── lib/
│   ├── main.dart                        # Entrypoint, startup initialization, tab router, deep links
│   ├── models/
│   │   ├── models.dart                  # Tracker, TrackerField, Entry, TrackerGoal, TrackerAnalysis, Category
│   │   ├── user_profile.dart            # UserProfile (coins, trophies, avatarState, isPro, streakCount)
│   │   ├── shop_item.dart               # ShopItem (custom SVG metadata, layerPriority, prices) & UserPurchase
│   │   ├── tracker_achievement.dart     # TrackerAchievement goal milestones
│   │   └── sync_queue.dart              # Offline sync queue items
│   ├── providers/
│   │   └── app_state.dart               # AppState ChangeNotifier (central business logic & UI reactive state)
│   ├── screens/
│   │   ├── home_screen.dart             # Dashboard, summary card, tracker list, search, category filters
│   │   ├── profile_screen.dart          # Stats, Avatar Studio customizer, Trophy Road, auth switcher
│   │   ├── analysis_screen.dart         # AI Insights Engine, plottable variable picker, markdown reports
│   │   ├── settings_screen.dart         # Themes, notifications, sync, feedback, account deletion, pro paywall
│   │   ├── create_tracker_screen.dart   # Tracker builder with field types, units, icons, templates
│   │   ├── tracker_view_screen.dart     # Tracker metrics chart, entry logger, history, goals, confetti
│   │   ├── schema_editor_screen.dart    # Schema modification & column field migrations
│   │   ├── log_history_screen.dart      # Full log entry history manager with date filters
│   │   ├── notification_builder_screen.dart # Reminder ping scheduler
│   │   ├── trophy_analytics_screen.dart # Achievement deep dive & streak stats
│   │   ├── onboarding_screen.dart       # Guided showcase tour & feature introduction
│   │   ├── login_screen.dart            # Supabase email/password & Google OAuth sign-in
│   │   ├── update_password_screen.dart  # Deep-linked password recovery screen
│   │   ├── admin_broadcast_screen.dart  # Superadmin remote notification & announcement editor
│   │   ├── privacy_policy_screen.dart   # Legal terms & privacy policy viewer/agreement
│   │   └── subscription_page.dart       # Pro subscription fallback & feature comparison screen
│   ├── services/
│   │   ├── auth_service.dart            # Sign-out, account & data deletion, anonymous re-auth & Google OAuth
│   │   ├── base_database_service.dart   # Abstract database interface contract
│   │   ├── database_service.dart        # Proxy router switching between Local & Supabase DB
│   │   ├── local_database_service.dart  # SQLite implementation with schema migration
│   │   ├── supabase_database_service.dart # Supabase REST API implementation
│   │   ├── sync_engine.dart             # Bi-directional cloud-local sync & tombstone cleaner
│   │   ├── ai_service.dart              # Supabase Edge Function AI report caller
│   │   ├── monetization_service.dart    # Free tier tracker limits & ad bonus slot tracking
│   │   ├── purchases_service.dart       # RevenueCat SDK initialization, paywall launcher & Supabase sync
│   │   ├── ad_service.dart              # AdMob Rewarded Video controller
│   │   ├── shop_service.dart            # Server-driven cosmetic catalog & coin purchases
│   │   ├── notification_service.dart    # Alarm scheduler & notification click handler
│   │   ├── remote_broadcast_service.dart # Realtime Supabase broadcast channel listener
│   │   ├── telemetry_service.dart       # Daily active pulse & feature usage telemetry
│   │   ├── feedback_service.dart        # In-app user feedback submission to Supabase
│   │   └── navigation_service.dart      # Global navigator key provider
│   ├── utils/
│   │   ├── theme.dart                   # AppTheme (Light, Dark, Blossom Pink color tokens & extensions)
│   │   ├── avatar_assets.dart           # DiceBear style mappings & asset catalogs
│   │   ├── constants.dart               # Global configuration constants
│   │   ├── error_mapper.dart            # User-friendly error message translator
│   │   ├── auth_error_mapper.dart       # Authentication-specific error handling
│   │   └── string_utils.dart            # String manipulation helpers
│   └── widgets/
│       ├── active_notifications_modal.dart # Scheduled notifications manager sheet
│       ├── analysis_history_modal.dart  # Historical AI analysis report viewer
│       ├── app_scrollable_container.dart# Responsive scroll wrapper
│       ├── create_category_bottom_sheet.dart # Custom category creator modal
│       ├── custom_avatar_renderer.dart  # 9-Layer custom SVG + DiceBear avatar stack
│       ├── feedback_modal.dart          # In-app feedback submission modal
│       ├── flexi_error_ui.dart          # Unified error snackbars and alerts
│       ├── galaxy_quest_view.dart       # Animated Trophy Road milestone timeline
│       ├── gamified_progress_card.dart  # Core habit progress ring card
│       ├── glass_container.dart         # Glassmorphism container widget
│       ├── goal_configure_sheet.dart    # Target goal editor modal with rewards
│       ├── home_summary_card.dart       # Edge-to-edge Quest card widget
│       ├── limit_reached_modal.dart     # Tracker limit paywall / ad prompt modal
│       ├── sakura_background.dart       # Custom painted cherry blossom background & falling petals
│       └── spotlight_chalk_overlay.dart # Spotlight cutout aperture & chalk pointer overlay
├── android/                             # Android native build files & release keystore
├── ios/                                 # iOS native project & Xcode configurations
├── codemagic.yaml                       # Automated CI/CD pipeline configuration
└── pubspec.yaml                         # Package dependencies & asset configuration
```

---

## 4. State Management Architecture (`AppState`)

FlexiTrack utilizes a centralized `AppState` provider (`lib/providers/app_state.dart`) extending `ChangeNotifier`.

### Key State Properties & Reactive Hubs:
* **Trackers & Entries:** `List<Tracker> trackers`, `List<Category> categories`, `List<Entry> recentEntries`.
* **Profile & Gamification:** `UserProfile? _profile`, `int userCoins`, `int userTrophies`, `int dailyStreak`, `List<TrackerAchievement> activeQuestsAchievements`.
* **Cosmetic Shop & Avatar Studio:** `List<ShopItem> shopItems`, `Set<String> serverUnlockedVariants`, `List<ShopItem> equippedCustomItems`, `bool isShopLoading`, `avatarState` local and cloud persistence.
* **Monetization & Entitlements:** `bool isPro`, `int adsWatchedByFeature`, `int bonusTrackers`.
* **Theme:** `String activeTheme` (`'system'`, `'light'`, `'dark'`, `'blossom'`).
* **Authentication & Recovery:** `bool passwordRecoveryPending` (fires when password recovery deep link is handled).

---

## 5. Hybrid Database & Bi-Directional Cloud Synchronization

FlexiTrack implements an offline-first hybrid architecture:

```mermaid
graph LR
    User[User Actions] --> DBProxy[DatabaseService Proxy]
    DBProxy -->|Guest Mode| SQLite[Local SQLite DB]
    DBProxy -->|Authenticated| SupabaseDB[Supabase Cloud DB]
    SyncEngine[SyncEngine] -->|Sign-In / Upgrade| Push[Push Local Data UP]
    SyncEngine -->|Sign-In| Pull[Pull & Merge Cloud Data DOWN]
    SyncEngine -->|Deletions| SoftDelete[Propagate Tombstones & Cleanup]
```

### Sync Strategy (`SyncEngine`):
1. **Unauthenticated / Guest Users:** All CRUD operations route to `LocalDatabaseService` (`sqflite`).
2. **On User Sign-In / Pro Upgrade:** 
   - `SyncEngine.executeUpgrade(userId)` uploads local orphan trackers, entries, categories, and goals to Supabase.
   - `SyncEngine.pullCloudToLocal()` downloads cloud records and merges them into SQLite.
3. **Tombstone Cleanup (`syncDeletions`):** Deletions are tracked via `is_deleted` flags in SQLite and propagated to Supabase to prevent deleted records from resurrecting during pull operations.

---

## 6. Avatar Studio & 9-Layer Custom Depth Engine

FlexiTrack features a vector avatar rendering engine (`CustomAvatarRenderer`) supporting both procedural DiceBear Avataaars and custom-designed 280×280 SVG shop items:

```
[Layer 8] Front Foreground Accessories (Pets, Masks, Front Handhelds)
 └── [Layer 7] Headwear & Top Hair (Hats, Beanies, Crowns, Helmets)
      └── [Layer 6] Glasses & Eyewear (Sunglasses, Monocles, Goggles)
           └── [Layer 5] Eyes & Eyebrows (Custom Eyes, Tattoos around eyes)
                └── [Layer 4] Facial Features (Mouths, Beards, Face Paint)
                     └── [Layer 3] Clothing & Tops (Hoodies, Shirts, Armor)
                          └── [Layer 2] Base Head & Skin (DiceBear Avataaars Base)
                               └── [Layer 1] Back Hair & Capes (Long Hair Back, Capes, Wings)
                                    └── [Layer 0] Backgrounds (Auras, Glows, Card Backs)
```

* **Layer Isolation:** Custom equipped items suppress corresponding base layers in the DiceBear URL query, preventing visual overlap.
* **Instant Offline Persistence:** Avatar configuration is cached immediately to `SharedPreferences` (`avatarState`) and asynchronously synchronized with Supabase `profiles.avatar_state`.

---

## 7. Monetization & Subscription Architecture

FlexiTrack implements a hybrid monetization model:

### A. Free Tier
* **Active Tracker Limit:** Maximum of **7 active trackers**.
* **Extra Slots:** Users can watch Google Mobile Ads Rewarded Videos to unlock bonus tracker slots beyond the limit of 7.
* **AI Analysis Limit:** 5 AI insight reports per month (supported by rewarded ads).

### B. Pro Tier (`RevenueCat`)
* **Entitlement:** `"pro"` entitlement checked via `PurchasesService`.
* **Benefits:** Unlimited active trackers, unlimited AI reports, zero ads, all themes, and priority cloud sync.
* **Paywall Delivery:** Native over-the-air paywalls designed in RevenueCat dashboard via `PurchasesUiFlutter`, with graceful fallback to `SubscriptionPage`.

---

## 8. Authentication, Security, Sign-Out & Account Deletion

Managed via `AuthService` (`lib/services/auth_service.dart`):

1. **Email / Password Sign-Up:** Includes client-side pre-flight duplicate username check on `profiles` table to prevent 422 database rollback errors.
2. **Native Google OAuth:** Direct credential exchange using ID Tokens, with automated profile initialization ("Zombie Account Patch").
3. **Deep-Link Password Recovery:** Cold and warm deep link listener (`flexitrack://reset-password`) routing directly to `UpdatePasswordScreen`.
4. **Secure Sign-Out Pipeline:** 
   - Wipes Supabase auth session.
   - Clears `SharedPreferences` cache.
   - Wipes local SQLite database via `LocalDatabaseService.instance.wipeDatabase()`.
   - Cancels all OS-scheduled notification alarms.
   - Resets in-memory `AppState`.
   - Re-authenticates anonymously to maintain valid session tokens for guest operations.
5. **Account & Data Deletion (`deleteAccountAndData`):**
   - Cascades cloud deletion of user trackers, entry logs, goals, achievements, user purchases, and profile row in Supabase.
   - Executes local data wipe and resets session anonymously.

---

## 9. Themes & Design Aesthetics

FlexiTrack features 4 curated theme modes in `lib/utils/theme.dart`:
1. **System Default:** Mirrors device dark/light settings.
2. **Light Theme:** Modern indigo-accented design (`#2563EB`).
3. **Dark Theme:** Deep dark violet background (`#0F172A`).
4. **Blossom Pink 🌸 Theme:** Customized theme (`#FF85A7`) with `SakuraBackground`, rendering interactive custom-painted cherry blossom flowers and animated falling petals across all screens.

---

## 10. Build, Keystore & CI/CD Pipeline

### Keystore Information:
* **Keystore File:** `android/app/flexitrack.jks`
* **Keystore Password:** `Kian!23456`
* **Key Alias:** `flexitrack`
* **Package Name:** `com.kitech.flexitrack`

### CI/CD (`codemagic.yaml`):
Codemagic is configured to automatically trigger production Android builds on commits to `main` branch:
1. Dependency installation (`flutter pub get`).
2. Build runner code generation (`dart run build_runner build --delete-conflicting-outputs`).
3. Android App Bundle compilation (`flutter build appbundle --release`).

---

## 11. Maintenance Checklist & Release Readiness

* ✅ **Zero Compilation Errors:** Verified build health across all screens via `flutter analyze`.
* 🔄 **Database Migrations:** When altering SQLite schema in `LocalDatabaseService`, increment `_databaseVersion` and supply corresponding `onUpgrade` migration scripts.
* 🔐 **Google OAuth Fingerprints:** Always register new SHA-1 fingerprints (Local Release Keystore & Google Play App Signing) in Google Cloud Console.
