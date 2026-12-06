# 🚀 FlexiTrack — AI-Powered Personal Data Tracker

**FlexiTrack** (`v2.0.0+33`) is an all-in-one Flutter application that empowers users to create custom trackers for any habit, metric, mood, finance item, or goal. Featuring a hybrid offline-first architecture, AI multi-variable correlation insights, a gamified Trophy Road and Quests reward system, an Avatar Studio with a 9-layer custom SVG depth engine, RevenueCat Pro subscriptions, Google Mobile Ads integration, and curated themes (including an animated Blossom Pink cherry blossom mode).

---

## ✨ Key Features

* 📊 **Custom Tracker Builder:** Create dynamic trackers with custom fields: Number Sliders, Checkboxes, Text, Durations, Ratings, and Dropdowns/Choice Chips with custom units and validation rules.
* 🤖 **FlexiAgent Conversational Copilot & Episodic Memory:** Interactive AI habit designer and performance coach (`AgentCopilotScreen`). Features proactive 2-turn adaptive discovery questioning, automatic personal fact extraction (`agent_memories` SQLite table), deep context injection (streaks, goals, and 35+ recent SQLite entry check-ins), interactive pre-build customization with bubbly category chips, and a 1-ad batch unlock for free users.
* 🧭 **Interactive Guided Onboarding Tours:** Hand-crafted chalk spotlight overlays (`SpotlightChalkOverlay`) with dynamic top/bottom positioning, auto-scroll transitions, and live prompt typewriter animations that teach users how to build trackers and analyze multi-habit correlations.
* 🔬 **AI Multi-Variable Correlation Engine & Daily Reports:** Select multiple metrics across trackers to generate AI-driven Markdown insight reports powered by Gemini / OpenAI via Supabase Edge Functions. Includes an ad-gated Daily Report button for instant summaries of the day's logs.
* 💾 **Physical On-Device File Persistence & Brain Memory Sync:** Analysis reports are saved to device storage as physical `.md` and `.json` files via `AnalysisFileService` (`flexitrack_analyses/`), fully shareable offline, and synced directly into `AgentMemoryService` so the AI copilot maintains continuous awareness of past findings.
* 🏆 **Gamification, Quests & Trophy Road:** Earn Trophies by logging daily entries and configuring goals (`TrackerGoal`). Goals spanning 7+ days unlock Bronze, Silver & Gold Trophy milestones! Progress along the visual Galaxy / Blossom Quest Trophy Road (`GalaxyQuestView`) with real-time in-app quest progress notifications and confetti celebrations.
* 🎨 **Avatar Studio & 9-Layer Custom Depth Engine:** Customize your avatar with DiceBear Avataaars base and custom 280×280 SVG shop items layered in priority order (`CustomAvatarRenderer`). Instant local caching via `SharedPreferences` and cloud profile persistence.
* 🔄 **Hybrid Database & Cloud Sync:** Seamless offline-first operation using SQLite (`sqflite`). Automatic background bi-directional synchronization with Supabase upon sign-in or Pro upgrade.
* 💰 **Monetization Architecture:** 
  * Free Tier: Up to 7 active trackers, ad-supported bonus tracker slot unlocks, and 1-ad batch unlocks for AI-generated systems via Google Mobile Ads Rewarded Video.
  * Pro Tier: Native RevenueCat paywall (`PurchasesUiFlutter`) for unlimited trackers, unlimited AI reports, and ad-free experience.
* 🌸 **Rich Theme Engine:** Supports System Default, Light, Dark, and **Blossom Pink 🌸** (featuring dynamic background cherry blossoms and falling petal animations via `SakuraBackground`).
* 🔔 **Local & Remote Notifications:** Custom reminder scheduler using `flutter_local_notifications` plus real-time Supabase remote broadcast system alerts (`RemoteBroadcastService`).
* 🔐 **Supabase Authentication & Google Sign-In:** Email/Password authentication with pre-flight duplicate username check, native Google OAuth sign-in (`google_sign_in: ^7.2.0`), deep-linked password recovery (`flexitrack://reset-password`), and clean anonymous re-auth upon sign-out (`AuthService`).
* 🗑️ **Account & Privacy Management:** Full self-service account and data deletion (`AuthService.deleteAccountAndData`) cascading deletion through cloud tables and wiping local databases.
* 💬 **In-App Feedback Engine:** Directly submit user feedback (`FeedbackService` & `FeedbackModal`) stored in Supabase with app version and device metadata.

---

## 🛠️ Technology Stack

| Component | Technology |
| :--- | :--- |
| **Framework** | Flutter (Dart SDK `^3.11.0`) |
| **State Management** | Provider (`provider: ^6.1.5+1`) |
| **Local Database** | SQLite (`sqflite: ^2.4.2`), `flutter_secure_storage: ^10.0.0` |
| **Cloud Database & Auth** | Supabase Flutter (`supabase_flutter: ^2.4.0`) |
| **Google Sign-In** | Native Google Sign-In (`google_sign_in: ^7.2.0`) |
| **Monetization & Billing** | RevenueCat (`purchases_flutter: ^10.2.3`, `purchases_ui_flutter: ^10.2.3`), AdMob (`google_mobile_ads: ^7.0.0`) |
| **Data Visualization** | `fl_chart: ^1.1.1` |
| **Avatar Rendering** | DiceBear API (`dice_bear: ^1.0.2`), `flutter_svg: ^2.2.3` |
| **Gamification & VFX** | `confetti: ^0.8.0` |
| **Showcase Tours** | `showcaseview: ^5.0.1` |
| **Deep Links** | `app_links: ^6.4.0` |
| **Local Notifications** | `flutter_local_notifications: ^21.0.0` |
| **Background Tasks** | `workmanager: ^0.9.0` |

---

## 📁 Directory Structure

```text
FlexiTrack/
├── assets/                  # Icons, custom shop SVGs, splash screen assets
├── env/                     # Environment configuration (Envied)
├── lib/
│   ├── main.dart            # Main entrypoint, initialization, and root layout
│   ├── models/              # Data models (Tracker, Entry, UserProfile, ShopItem, Goal, AgentActionPlan, etc.)
│   ├── providers/           # Global state management (AppState)
│   ├── screens/             # 17 application screens (Home, Profile, Copilot, Analysis, Settings, etc.)
│   ├── services/            # 20 decoupled core services (Agent, Executor, Memory, AnalysisFile, Auth, Sync, etc.)
│   ├── utils/               # Themes, styling, constants, error mappers, avatar assets
│   └── widgets/             # 16 reusable UI components, modals, custom painted backgrounds
├── android/                 # Android native project & release keystore
├── ios/                     # iOS native project & Xcode configurations
├── codemagic.yaml           # CI/CD automated build pipeline
├── pubspec.yaml             # Flutter package manifest & dependencies
├── app-flow.md              # Technical architecture & complete workflow document
├── handoff.md               # Complete developer handoff documentation
├── custom_avatar_item_spec.md # Graphic artist avatar SVG specification & layering guide
└── signup_diagnosis.md      # Supabase & Google OAuth setup & diagnostic guide
```

---

## 🚀 Getting Started

### Prerequisites
* Flutter SDK `3.11.0` or higher
* Android SDK (API 21+) / Xcode 14+ for iOS
* Supabase project with `trackers`, `entries`, `categories`, `profiles`, `shop_items`, `user_purchases`, `app_feedback`, and `system_broadcasts` tables configured.

### Environment Setup
Create a `.env` file in the root `FlexiTrack/` directory:

```env
SUPABASE_URL=https://your-supabase-project.supabase.co
SUPABASE_ANON_KEY=your-supabase-anon-key
REVENUECAT_ANDROID_KEY=your-revenuecat-android-public-key
REVENUECAT_IOS_KEY=your-revenuecat-ios-public-key
```

Run build runner to generate the `lib/env/env.g.dart` file:
```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

---

## 📦 Build & Release

### Android Release Build
To generate a production APK or App Bundle using the release keystore (`android/app/flexitrack.jks`):

```bash
# Build Release APK
flutter build apk --release

# Build Android App Bundle (AAB for Google Play)
flutter build appbundle --release
```

---

## 📄 License & Rights

Copyright © 2026 FlexiTrack (KITECH). All rights reserved.
