# 📋 FlexiTrack — Developer Handoff & Technical Architecture Guide

**FlexiTrack** (`v1.0.0+21`) is a cross-platform Flutter application for personal data tracking, habit formation, AI correlation insights, and gamified goal achievement.

This document is the definitive handoff guide for engineering teams, project maintainers, and AI coding assistants working on FlexiTrack.

---

## 1. Executive Summary & Core Value Proposition

FlexiTrack provides users with complete flexibility in designing custom data trackers (habits, health metrics, financial logs, productivity, moods). Key differentiators:
* **Hybrid Offline-First Sync:** Frictionless guest access using SQLite, with seamless cloud backup and multi-device sync via Supabase upon sign-in.
* **AI-Powered Correlation Engine:** Multi-variable AI insights that detect correlations between logged habits, metrics, and mood scores.
* **Interactive Guided Showcase Overlay:** Hand-drawn chalk arrows and spotlight cutout apertures (`SpotlightChalkOverlay`) pointing directly to real interactive controls across demo tours.
* **Gamified Trophy Road & Avatar Shop:** Users earn Coins and Trophies by logging entries and completing goals, unlocking avatar cosmetics.
* **Daily Quest Progress Notifications:** Instant in-app notifications on entry save informing users of their active Quest progression (`🚀 Quest Progress Advanced!` / `🦋 Blossom Quest Advanced!`).
* **Integrated Monetization Model:** Hybrid model combining Google Mobile Ads (Rewarded Video slots for free users) and RevenueCat Pro Subscriptions (unlimited trackers, unlimited AI reports).
* **Curated Visual Aesthetics:** Support for 4 theme modes, including **Blossom Pink 🌸** featuring dynamic custom-painted background cherry blossoms and falling petals.

---

## 2. Technology Stack & Key Dependencies

| Domain | Technology / Package | Version | Purpose |
| :--- | :--- | :--- | :--- |
| **Framework** | Flutter / Dart | `^3.11.0` | Cross-platform UI & application runtime |
| **State Management** | Provider | `^6.1.5+1` | Global state container (`AppState`) |
| **Local Storage** | SQLite (`sqflite`) | `^2.4.2` | Offline-first relational database |
| **Cloud Backend** | Supabase Flutter | `^2.4.0` | Cloud database, authentication, real-time |
| **Billing & Paywall** | RevenueCat | `^10.2.3` | Subscription entitlements (`pro`) |
| **Ad Monetization** | Google Mobile Ads | `^7.0.0` | Production Rewarded Video Ads |
| **Data Viz** | FL Chart | `^1.1.1` | Metric line/bar charts |
| **Vector Avatars** | DiceBear API | `^1.0.2` | Dynamic SVG user avatar generation |
| **Deep Links** | App Links | `^6.4.0` | URL scheme handling (`flexitrack://`) |
| **Local Reminders** | Flutter Local Notifications | `^21.0.0` | Device notification alarms |
| **Background Services** | Workmanager | `^0.9.0` | Android OS task dispatcher |

---

## 3. Directory Layout & Key File Responsibilities

```text
FlexiTrack/
├── assets/
│   └── icons/icon.png                   # Launcher icon & splash asset
├── env/
│   ├── env.dart                         # Envied interface class
│   └── env.g.dart                       # Generated obfuscated env secrets
├── lib/
│   ├── main.dart                        # App entrypoint, initializations, tab router, startup modals
│   ├── models/
│   │   ├── models.dart                  # Tracker, Field, Entry, TrackerGoal, TrackerAnalysis, Category
│   │   ├── user_profile.dart            # UserProfile (coins, trophies, avatarUrl, isPro)
│   │   ├── shop_item.dart               # ShopItem catalog & UserPurchase models
│   │   ├── tracker_achievement.dart     # TrackerAchievement goal milestones
│   │   └── sync_queue.dart              # Offline sync queue items
│   ├── providers/
│   │   └── app_state.dart               # AppState ChangeNotifier (central state hub, dailyStreak getter)
│   ├── screens/
│   │   ├── home_screen.dart             # Dashboard, summary card, tracker list, search, category filters
│   │   ├── profile_screen.dart          # Stats, avatar customization, Trophy Road, auth toggle
│   │   ├── analysis_screen.dart         # AI Insights Engine, plottable variable picker, markdown view
│   │   ├── settings_screen.dart         # Themes, notification management, cloud sync, RevenueCat paywall
│   │   ├── create_tracker_screen.dart   # Tracker builder with field types, units, icons, templates
│   │   ├── tracker_view_screen.dart     # Single tracker metrics chart, entry logger, history, goals
│   │   ├── schema_editor_screen.dart    # Schema modification & column field migrations
│   │   ├── log_history_screen.dart      # Full log entry history manager with date filters
│   │   ├── notification_builder_screen.dart # Reminder ping scheduler
│   │   ├── trophy_analytics_screen.dart # Achievement deep dive & streak stats
│   │   ├── onboarding_screen.dart       # Guided showcase tour
│   │   ├── login_screen.dart            # Supabase email/password & Google OAuth sign-in
│   │   ├── update_password_screen.dart  # Deep-linked password recovery screen
│   │   └── admin_broadcast_screen.dart  # Superadmin remote notification & announcement editor
│   ├── services/
│   │   ├── database_service.dart        # Proxy router switching between Local & Supabase DB
│   │   ├── local_database_service.dart  # SQLite implementation with schema migration
│   │   ├── supabase_database_service.dart # Supabase REST API implementation
│   │   ├── sync_engine.dart             # Bi-directional cloud-local sync & tombstone cleaner
│   │   ├── ai_service.dart              # Supabase Edge Function AI report caller
│   │   ├── monetization_service.dart    # Free tier tracker limits & ad bonus slot tracking
│   │   ├── purchases_service.dart       # RevenueCat SDK initialization & paywall launcher
│   │   ├── ad_service.dart              # AdMob Rewarded Video controller
│   │   ├── shop_service.dart            # Server-driven cosmetic catalog & coin purchases
│   │   ├── notification_service.dart    # Alarm scheduler & notification click handler
│   │   ├── remote_broadcast_service.dart # Realtime Supabase broadcast channel listener
│   │   └── telemetry_service.dart       # Daily active pulse & feature usage telemetry
│   ├── utils/
│   │   ├── theme.dart                   # AppTheme (Light, Dark, Blossom Pink color tokens)
│   │   ├── avatar_assets.dart           # DiceBear style mappings & asset catalogs
│   │   └── error_mapper.dart            # User-friendly error message translator
│   └── widgets/
│       ├── sakura_background.dart       # Custom painted cherry blossom background & falling petals
│       ├── home_summary_card.dart       # Edge-to-edge Quest card widget
│       ├── galaxy_quest_view.dart       # Animated Trophy Road milestone timeline
│       ├── spotlight_chalk_overlay.dart # Spotlight cutout aperture & chalk pointer overlay
│       ├── goal_configure_sheet.dart    # Target goal editor modal with rewards
│       ├── limit_reached_modal.dart     # Tracker limit paywall / ad prompt modal
│       └── active_notifications_modal.dart # Scheduled notifications manager sheet
├── android/                             # Android native build files & release keystore
├── codemagic.yaml                       # Automated CI/CD pipeline configuration
└── pubspec.yaml                         # Package dependencies & asset configuration
```

---

## 4. State Management Architecture (`AppState`)

FlexiTrack utilizes a centralized `AppState` provider (`lib/providers/app_state.dart`) wrapping `ChangeNotifier`.

### Key State Properties:
* **Trackers & Entries:** `List<Tracker> trackers`, `List<Category> categories`, `List<Entry> recentEntries`.
* **Profile & Gamification:** `UserProfile? _profile`, `int userCoins`, `int userTrophies`, `int dailyStreak`, `List<TrackerAchievement> activeQuestsAchievements`.
* **Cosmetic Shop:** `List<ShopItem> shopItems`, `Set<String> serverUnlockedVariants`, `bool isShopLoading`.
* **Monetization & Limits:** `bool isPro`, `int adsWatchedByFeature`, `int bonusTrackers`.
* **Theme:** `String activeTheme` (`'system'`, `'light'`, `'dark'`, `'blossom'`).
* **Password Recovery Flag:** `bool passwordRecoveryPending` set when auth state fires a recovery event.

---

## 5. Hybrid Database & Bi-Directional Cloud Synchronization

FlexiTrack implements an offline-first hybrid architecture:

```mermaid
graph LR
    User[User Actions] --> DBProxy[DatabaseService Proxy]
    DBProxy -->|Guest Mode| SQLite[Local SQLite DB]
    DBProxy -->|Authenticated| SupabaseDB[Supabase Cloud DB]
    SyncEngine[SyncEngine] -->|Sign-In| Push[Push Local Data UP]
    SyncEngine -->|Sign-In| Pull[Pull & Merge Cloud Data DOWN]
    SyncEngine -->|Deletions| SoftDelete[Propagate Tombstones & Cleanup]
```

### Sync Strategy (`SyncEngine`):
1. **Unauthenticated / Guest Users:** All CRUD operations route to `LocalDatabaseService` (`sqflite`).
2. **On User Sign-In:** 
   - `SyncEngine.executeUpgrade(userId)` uploads local orphan trackers and entries to Supabase.
   - `SyncEngine.pullCloudToLocal()` downloads cloud records and merges them into SQLite.
3. **Tombstone Cleanup (`syncDeletions`):** Deletions are tracked via `is_deleted` flags in SQLite and propagated to Supabase to prevent deleted records from resurrecting during pull operations.

---

## 6. Monetization & Subscription Architecture

FlexiTrack implements a two-tiered monetization strategy:

### A. Free Tier
* **Active Tracker Limit:** Maximum of **7 active trackers**.
* **Extra Slots:** Users can watch Google Mobile Ads Rewarded Videos to unlock bonus tracker slots beyond the limit of 7.
* **AI Analysis Limit:** 5 AI insight reports per month (supported by rewarded ads).

### B. Pro Tier (`RevenueCat`)
* **Entitlement:** `"pro"` entitlement checked via `PurchasesService`.
* **Benefits:** Unlimited active trackers, unlimited AI reports, zero ads, priority access.
* **Paywall Delivery:** Native over-the-air paywalls designed in RevenueCat dashboard via `PurchasesUiFlutter`.

---

## 7. Interactive Guided Showcase Overlay (`SpotlightChalkOverlay`)

- **Spotlight Aperture Cutout:** Uses path operations (`Path.combine(PathOperation.difference)`) to unmask real interactive screen controls while dimming background elements.
- **Hand-Drawn Chalk Pointer Arrow:** Sweeps out gracefully to connect instruction banner cards directly to targeted real buttons.
- **Relative Local Coordinates:** Converts global screen positions into local overlay coordinates (`overlayBox.globalToLocal`) for 100% exact button alignment across device sizes.

---

## 8. Gamification: Trophy Road, Quests & Avatar Shop

1. **Tracker Goals (`TrackerGoal`):** Users set target goals (Log Count or Specific Field Metric target with end date).
2. **Rewards:** Completing goals awards **Coins** and **Trophies**, triggering confetti celebrations.
3. **Edge-to-Edge Quest View (`GalaxyQuestView`):** Expanded fullscreen mode leaves no inner padding or margins, presenting a seamless gamified galaxy/blossom timeline.
4. **Quest Progress In-App Notifications:** Real-time feedback whenever entries are logged:
   - **Galaxy Mode:** `🚀 Quest Progress Advanced! Planet X/7 unlocked! (Streak: Y Days)`
   - **Blossom Mode:** `🦋 Blossom Quest Advanced! Flower X/7 bloomed! (Streak: Y Days)`
5. **Avatar Shop (`ShopService`):** Users spend earned Coins to unlock vector avatar styles rendered via `DiceBear`.

---

## 9. Remote Broadcast & Admin Announcement System

Superadmins can send real-time announcements to app users without deploying app updates:
* **Service:** `RemoteBroadcastService` subscribes to real-time changes on the Supabase `system_broadcasts` table.
* **Format Options:** Popups, top alert banners, notification bars, or full-screen dialogs.
* **Audience Target:** All users, Free users only, or Pro users only.
* **CTR Tracking:** Automatically logs impressions (`views_count`), clicks (`clicks_count`), and dismissals (`dismiss_count`).
* **Admin Portal:** `AdminBroadcastScreen` allows admins to compose, preview, send, and track broadcasts.

---

## 10. Themes & Design Aesthetics

FlexiTrack features 4 curated theme modes in `lib/utils/theme.dart`:
1. **System Default:** Mirrors device dark/light settings.
2. **Light Theme:** Modern indigo-accented design (`#2563EB`).
3. **Dark Theme:** Deep dark violet background (`#0F172A`).
4. **Blossom Pink 🌸 Theme:** Customized theme (`#FF85A7`) with `SakuraBackground`, rendering interactive custom-painted cherry blossom flowers and animated falling petals across all screens.

---

## 11. Build, Keystore & CI/CD Pipeline

### Keystore Information:
* **Keystore File:** `android/app/flexitrack.jks`
* **Keystore Password:** `Kian!23456`
* **Key Alias:** `flexitrack`
* **Package Name:** `com.kitech.flexitrack`

### CI/CD (`codemagic.yaml`):
Codemagic is configured to automatically trigger production Android builds on commits to `main` branch, running:
1. Dependency installation (`flutter pub get`).
2. Build runner code generation (`dart run build_runner build`).
3. Android App Bundle compilation (`flutter build appbundle --release`).

---

## 12. Maintenance Checklist & Release Readiness

* ✅ **Zero Compilation Errors:** Verified build health across all screens via `flutter analyze`.
* 🔄 **Database Migrations:** When altering SQLite schema in `LocalDatabaseService`, increment `_databaseVersion` and supply corresponding `onUpgrade` migration scripts.
* 🔐 **Google OAuth Fingerprints:** Always register new SHA-1 fingerprints in Google Cloud Console whenever changing build keys or uploading to Google Play App Signing.
