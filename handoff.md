# 📋 FlexiTrack — Developer Handoff & Technical Architecture Guide

**FlexiTrack** (`v2.0.0+33`) is a production-ready, cross-platform Flutter application for personal data tracking, habit formation, conversational AI copilot coaching, multi-variable correlation insights, gamified achievement milestones, and custom avatar styling.

This document is the definitive technical architecture and handoff guide for engineering teams, maintainers, and AI coding assistants working on FlexiTrack.

---

## 1. Executive Summary & Core Value Proposition

FlexiTrack provides users with complete flexibility in designing custom data trackers (habits, health metrics, financial logs, productivity timers, mood ratings). Key architectural pillars and differentiators:

* **Hybrid Offline-First Sync:** Frictionless guest access backed by local SQLite (`sqflite`), with bi-directional cloud synchronization, user profile migration, and conflict-resolved tombstone propagation via Supabase upon sign-in.
* **FlexiAgent Conversational Copilot & Episodic Memory:** Natural language habit architect and performance coach (`AgentCopilotScreen`, `AgentService`, `AgentExecutor`, `AgentMemoryService`). Features proactive 2-turn adaptive discovery questioning, automatic personal fact extraction (`agent_memories` SQLite table), deep context injection (streaks, goals, and 35+ recent SQLite entry check-ins), interactive pre-build customization with bubbly category chips, and a 1-ad batch unlock for free users.
* **AI-Powered Correlation Engine & Daily Reports:** Multi-variable AI insights detecting correlations between logged habits, metrics, and mood scores powered by Supabase Edge Functions (`generate-ai-response`). Includes ad-gated Daily Report generation summarizing daily progress and actionable coaching.
* **Physical Device File Persistence & Brain Memory Sync:** Analysis reports are saved to device storage as physical `.md` and `.json` files via `AnalysisFileService` (`flexitrack_analyses/`), fully readable and shareable offline, and synced directly into `AgentMemoryService` so the AI copilot maintains continuous awareness of past findings.
* **Interactive Guided Showcase Overlay:** Hand-drawn chalk arrows and spotlight cutout apertures (`SpotlightChalkOverlay`) pointing directly to real interactive controls across feature onboarding tours.
* **Avatar Studio & 9-Layer Custom Depth Engine:** Dynamic vector avatar customizer powered by DiceBear Avataaars base combined with zero or more custom 280×280 SVG shop items (`CustomAvatarRenderer`), with offline caching in `SharedPreferences` (`avatarState`) and cloud profile persistence.
* **Gamified Trophy Road & Quests:** Users earn Coins and Trophies by logging entries and completing target goals (`TrackerGoal`). 7+ day goals unlock Bronze, Silver & Gold Trophy milestones (`GalaxyQuestView`).
* **Daily Quest Progress In-App Alerts:** Real-time feedback banners on entry save informing users of their active Quest advancement (`🚀 Quest Progress Advanced!` / `🦋 Blossom Quest Advanced!`).
* **Integrated Hybrid Monetization:** RevenueCat Pro Subscriptions (`purchases_flutter` / `purchases_ui_flutter` for unlimited trackers, unlimited AI reports, ad-free experience) combined with Google Mobile Ads (Rewarded Video slots for free users to unlock bonus trackers and 1-ad batch unlocks for AI-generated systems).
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
│   │   ├── agent_models.dart            # AgentActionPlan, TrackerPlan, CategoryPlan, ExtractedMemory
│   │   ├── models.dart                  # Tracker, TrackerField, Entry, TrackerGoal, TrackerAnalysis, Category
│   │   ├── user_profile.dart            # UserProfile (coins, trophies, avatarState, isPro, streakCount)
│   │   ├── shop_item.dart               # ShopItem (custom SVG metadata, layerPriority, prices) & UserPurchase
│   │   ├── tracker_achievement.dart     # TrackerAchievement goal milestones
│   │   └── sync_queue.dart              # Offline sync queue items
│   ├── providers/
│   │   └── app_state.dart               # AppState ChangeNotifier (central business logic & UI reactive state)
│   ├── screens/
│   │   ├── admin_broadcast_screen.dart  # Superadmin remote notification & announcement editor
│   │   ├── agent_copilot_screen.dart    # Conversational AI copilot chat, pre-build customizer & batch launcher
│   │   ├── agent_settings_screen.dart   # Unified Agent Permissions & Teleported AI Memory settings screen
│   │   ├── analysis_screen.dart         # AI Insights Engine, daily reports, local file exports, markdown viewer
│   │   ├── create_tracker_screen.dart   # Tracker builder with field types, units, icons, templates
│   │   ├── home_screen.dart             # Dashboard, summary card, tracker list, search, category filters
│   │   ├── login_screen.dart            # Supabase email/password & Google OAuth sign-in
│   │   ├── log_history_screen.dart      # Full log entry history manager with date filters
│   │   ├── notification_builder_screen.dart # Reminder ping scheduler
│   │   ├── onboarding_screen.dart       # Guided showcase tour & feature introduction
│   │   ├── privacy_policy_screen.dart   # Legal terms & privacy policy viewer/agreement
│   │   ├── profile_screen.dart          # Stats, Avatar Studio customizer, Trophy Road, auth switcher
│   │   ├── schema_editor_screen.dart    # Schema modification & column field migrations
│   │   ├── settings_screen.dart         # Themes, notifications, sync, feedback, account deletion, pro paywall
│   │   ├── subscription_page.dart       # Pro subscription fallback & feature comparison screen
│   │   ├── tracker_view_screen.dart     # Tracker metrics chart, entry logger, history, goals, confetti
│   │   ├── trophy_analytics_screen.dart # Achievement deep dive & streak stats (zero-overflow Text.rich layout)
│   │   └── update_password_screen.dart  # Deep-linked password recovery screen
│   ├── services/
│   │   ├── ad_service.dart              # AdMob Rewarded Video controller
│   │   ├── agent_executor.dart          # Executes AgentActionPlan (categories, trackers, routines, goals, logs, mutations)
│   │   ├── agent_memory_service.dart    # Episodic user memory store (SQLite agent_memories & cloud sync)
│   │   ├── agent_service.dart           # Copilot reasoning orchestration, context prompt & memory extraction
│   │   ├── agent_settings_service.dart  # Agent permissions & privacy persistence (edit, delete, duplicate, log access)
│   │   ├── ai_service.dart              # Supabase Edge Function AI correlation analysis caller
│   │   ├── analysis_file_service.dart   # Physical .md and .json analysis report exporter & device storage manager
│   │   ├── auth_service.dart            # Sign-out, account & data deletion, anonymous re-auth & Google OAuth
│   │   ├── base_database_service.dart   # Abstract database interface contract
│   │   ├── database_service.dart        # Proxy router switching between Local & Supabase DB
│   │   ├── feedback_service.dart        # In-app user feedback submission to Supabase
│   │   ├── local_database_service.dart  # SQLite implementation with schema migration
│   │   ├── monetization_service.dart    # Free tier tracker limits & ad bonus slot tracking
│   │   ├── navigation_service.dart      # Global navigator key provider
│   │   ├── notification_service.dart    # Alarm scheduler & notification click handler
│   │   ├── purchases_service.dart       # RevenueCat SDK initialization, paywall launcher & Supabase sync
│   │   ├── remote_broadcast_service.dart # Realtime Supabase broadcast channel listener
│   │   ├── shop_service.dart            # Server-driven cosmetic catalog & coin purchases
│   │   ├── supabase_database_service.dart # Supabase REST API implementation
│   │   ├── sync_engine.dart             # Bi-directional cloud-local sync & tombstone cleaner
│   │   └── telemetry_service.dart       # Daily active pulse & feature usage telemetry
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
│       ├── home_gestures_guide_overlay.dart # Home swipe gestures onboarding overlay
│       ├── home_summary_card.dart       # Edge-to-edge Quest card widget
│       ├── limit_reached_modal.dart     # Tracker limit paywall / ad prompt modal
│       ├── sakura_background.dart       # Custom painted cherry blossom background & falling petals
│       └── spotlight_chalk_overlay.dart # Spotlight cutout aperture & chalk pointer overlay
├── android/                             # Android native build files & release keystore
├── ios/                                 # iOS native project & Xcode configurations
├── AI_AGENT_PROMPT_CATALOG.md          # Definitive prompt engineering & AI call schema catalog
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
   - `SyncEngine.executeUpgrade(userId)` uploads local orphan trackers, entries, categories, goals, and agent memories to Supabase.
   - `SyncEngine.pullCloudToLocal()` downloads cloud records and merges them into SQLite.
3. **Tombstone Cleanup (`syncDeletions`):** Deletions are tracked via `is_deleted` flags in SQLite and propagated to Supabase to prevent deleted records from resurrecting during pull operations.

---

## 6. FlexiAgent Conversational Copilot & Episodic Memory Architecture

FlexiAgent transforms the application from a manual schema builder into an intelligent, memory-aware personal habit coach:

```mermaid
graph TD
    User([User Chat Input]) --> Screen[AgentCopilotScreen]
    Screen --> Service[AgentService]
    Service --> Mem[AgentMemoryService: SQLite agent_memories]
    Service --> DB[DatabaseService: 35+ Recent Entries & Active Streaks]
    Service --> Edge[Supabase Edge Function: generate-ai-response]
    Edge --> Model[Gemini 3.8 Flash / GPT-4o]
    Model --> Plan[AgentActionPlan JSON]
    Plan --> Customizer[Pre-Build Customization Sheet]
    Customizer --> Executor[AgentExecutor]
    Executor --> App[AppState Provisioning: Categories, Trackers, Goals, Logs]
```

### Key Subsystems:
1. **Adaptive Discovery Protocol:**
   - For open-ended or personalized goals (e.g., "I want to lose weight" or "Prepare for a marathon"), the agent does not immediately create generic trackers.
   - It performs an adaptive discovery turn asking 1–2 focused questions with interactive chips (`suggested_replies`).
2. **Episodic Fact Extraction (`AgentMemoryService`):**
   - Extracts personal user facts (age, height, weight, target milestones, lifestyle preferences) from conversations.
   - Stores memories locally in SQLite `agent_memories` with key-value deduplication, injecting them into subsequent prompt headers so the AI never asks for the same info twice.
3. **Deep Logging History Awareness:**
   - Reads the user's active trackers, current streaks, core focus habits, and up to 35 recent entries from SQLite (`DatabaseService.getRecentEntries()`).
   - Injects entry check-ins into the context prompt, allowing the agent to provide coaching, congratulate streaks, and identify drop-offs.
4. **Interactive Pre-Build Customizer & Bubbly Categories:**
   - Proposed plans can group multiple trackers under a single category.
   - Users can tap "Customize Plan" to edit tracker names, fields, units, schedules, and select or create categories using the app's native bubbly category picker, custom icons, and color palettes.
5. **1-Ad Batch Unlock & Quota Exemption:**
   - Free-tier users who generate multi-tracker systems can watch a single Rewarded Video ad to unlock the entire batch.
   - Copilot conversational turns are exempt from the monthly 5-report analysis quota in `generate-ai-response/index.ts`.
6. **Agent Settings, Capabilities & Granular Permissions (`AgentSettingsService`):**
   - Configurable from a dedicated tabbed screen (`AgentSettingsScreen`) accessible from both the `AgentCopilotScreen` top bar (`Icons.tune_rounded`) and the main `SettingsScreen`:
     - **Edit Trackers (`canEditTrackers`):** Toggles permission for the agent to propose or execute tracker modifications (names, descriptions, metrics). Default: `true`.
     - **Remove / Delete Trackers (`canDeleteTrackers`):** Safeguard permission requiring explicit user toggle and confirmation modal. Prevents permanent tracker deletion. Default: `false`.
     - **Duplicate Trackers (`canDuplicateTrackers`):** Toggles ability for the agent to clone or duplicate existing trackers. Default: `true`.
     - **Access Activity Logs (`canAccessLogs`):** Strict privacy toggle. When disabled, SQLite entry queries are bypassed completely, preventing recent logs or historical data from being injected into the LLM prompt. Default: `true`.
   - Permissions are injected dynamically into the LLM system prompt context and enforced deterministically in `AgentExecutor`.
7. **Teleported AI Memory Hub:**
   - Episodic memory has been teleported from the legacy modal bottom sheet into a dedicated tab inside `AgentSettingsScreen`.
   - Users can review all stored facts, manually add new facts (`+ Add Fact`), delete individual facts, or wipe all episodic memory with a single tap.

---

## 7. Local Analysis Persistence & Brain Memory Sync

Analysis reports generated via `AnalysisScreen` bridge analytical insights with long-term memory:

1. **Physical On-Device Storage (`AnalysisFileService`):**
   - Automatically exports each analysis as formatted Markdown (`.md`) and raw JSON (`.json`) files to the device documents folder (`flexitrack_analyses/`).
   - Enables offline access, native device file browsing, and cross-app sharing via `share_plus`.
2. **AI Brain Memory Synchronization:**
   - Key findings, detected correlations, and habit warnings are automatically persisted into `AgentMemoryService`.
   - Ensures that FlexiAgent remains aware of past analysis trends during subsequent chat sessions.
3. **Daily Report Generator:**
   - Includes an ad-gated Daily Report button providing a summary of the current day's logs and actionable coaching tips.

---

## 8. Avatar Studio & 9-Layer Custom Depth Engine

FlexiTrack features a vector avatar rendering engine (`CustomAvatarRenderer`) supporting both procedural DiceBear Avataaars and custom-designed 280×280 SVG shop items:

```text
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

## 9. Monetization & Subscription Architecture

FlexiTrack implements a hybrid monetization model:

### A. Free Tier
* **Active Tracker Limit:** Maximum of **7 active trackers**.
* **Extra Slots:** Users can watch Google Mobile Ads Rewarded Videos to unlock bonus tracker slots beyond the limit of 7.
* **1-Ad Copilot Batch Unlock:** Watching 1 rewarded ad unlocks an entire multi-tracker system generated by the AI Copilot.
* **AI Analysis Limit:** 5 AI insight reports per month (supported by rewarded ads). Copilot chat turns are quota-exempt.

### B. Pro Tier (`RevenueCat`)
* **Entitlement:** `"pro"` entitlement checked via `PurchasesService`.
* **Benefits:** Unlimited active trackers, unlimited AI reports, zero ads, all themes, and priority cloud sync.
* **Paywall Delivery:** Native over-the-air paywalls designed in RevenueCat dashboard via `PurchasesUiFlutter`, with graceful fallback to `SubscriptionPage`.

---

## 10. Authentication, Security, Sign-Out & Account Deletion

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
   - Cascades cloud deletion of user trackers, entry logs, goals, achievements, user purchases, agent memories, and profile row in Supabase.
   - Executes local data wipe and resets session anonymously.

---

## 11. Themes & Design Aesthetics

FlexiTrack features 4 curated theme modes in `lib/utils/theme.dart`:
1. **System Default:** Mirrors device dark/light settings.
2. **Light Theme:** Modern indigo-accented design (`#2563EB`).
3. **Dark Theme:** Deep dark violet background (`#0F172A`).
4. **Blossom Pink 🌸 Theme:** Customized theme (`#FF85A7`) with `SakuraBackground`, rendering interactive custom-painted cherry blossom flowers and animated falling petals across all screens.

---

## 12. Build, Keystore & CI/CD Pipeline

### Keystore Information:
* **Keystore File:** `android/app/flexitrack.jks`
* **Keystore Password & Alias:** Configured securely via `android/key.properties` (gitignored)
* **Package Name:** `com.kitech.flexitrack`

### CI/CD (`codemagic.yaml`):
Codemagic is configured to automatically trigger production Android builds on commits to `main` branch:
1. Dependency installation (`flutter pub get`).
2. Build runner code generation (`dart run build_runner build --delete-conflicting-outputs`).
3. Android App Bundle compilation (`flutter build appbundle --release`).

---

## 13. Maintenance Checklist & Release Readiness

* ✅ **Zero Compilation Errors:** Verified build health across all screens via `flutter analyze`.
* 🔄 **Database Migrations:** When altering SQLite schema in `LocalDatabaseService`, increment `_databaseVersion` and supply corresponding `onUpgrade` migration scripts.
* 🔐 **Google OAuth Fingerprints:** Always register new SHA-1 fingerprints (Local Release Keystore & Google Play App Signing) in Google Cloud Console.

---

## 14. AI System & Prompt Architecture Documentation

FlexiTrack's AI architecture is fully documented and version-controlled across three core specifications:
1. **[AI Agent Prompt Catalog](file:///c:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/AI_AGENT_PROMPT_CATALOG.md):** Complete catalog of all 5 AI endpoints (`AI-01` through `AI-05`), their payload structures, model targets, parameters, and roles.
2. **[Fine-Tuned AI Prompts (v2.0 Production)](file:///c:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/AI_AGENT_FINETUNED_PROMPTS_V2.md):** The production-shipping prompt suite engineered specifically for fast-reasoning models (Claude Haiku 5.5 / Gemini 3.8 Flash) with XML structuring, token compaction (68% token reduction), analysis delegation rules, and native Rewarded Ad monetization gating.
3. **[Baseline Prompts Archive (v1.0)](file:///c:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/AI_PROMPTS_BASELINE_V1.md):** The original baseline prompt archive maintained as a permanent safety and rollback point.

