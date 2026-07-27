# 🚀 FlexiTrack — AI-Powered Personal Data Tracker

**FlexiTrack** (`v1.0.0+21`) is an all-in-one Flutter application that allows users to create custom trackers for any habit, metric, mood, finance item, or goal. Featuring a hybrid offline-first architecture, AI correlation insights, a gamified Trophy Road reward system, RevenueCat Pro subscriptions, Google Mobile Ads integration, and custom themes (including an animated Blossom Pink cherry blossom mode).

---

## ✨ Key Features

* 📊 **Custom Tracker Builder:** Create dynamic trackers with custom fields: Number Sliders, Checkboxes, Text, Durations, Ratings, and Dropdowns/Choice Chips.
* 🤖 **AI Correlation Engine:** Select multiple metrics across trackers to generate AI-driven Markdown insight reports powered by Gemini / OpenAI via Supabase Edge Functions.
* 🏆 **Gamification & Trophy Road:** Earn Coins and Trophies by logging entries and completing target goals. Progress through the visual Galaxy Quest Trophy Road and unlock avatar cosmetics in the Avatar Shop.
* 🔄 **Hybrid Database & Cloud Sync:** Seamless offline-first operation using SQLite (`sqflite`). Automatic background bi-directional synchronization with Supabase when logged in.
* 💰 **Monetization Architecture:** 
  * Free Tier: Up to 7 active trackers, ad-supported bonus tracker slot unlocks via Google Mobile Ads Rewarded Video.
  * Pro Tier: Native RevenueCat paywall for unlimited trackers, unlimited AI reports, and ad-free experience.
* 🎨 **Rich Theme Engine:** Supports System Default, Light, Dark, and **Blossom Pink 🌸** (featuring dynamic background cherry blossoms and falling petal animations).
* 🔔 **Local & Remote Notifications:** Custom reminder scheduler using `flutter_local_notifications` plus real-time Supabase remote broadcast system alerts (`RemoteBroadcastService`).
* 🔐 **Supabase Authentication:** Email/Password authentication with pre-flight duplicate username check, Google OAuth sign-in (release SHA-1 registered), and deep-linked password recovery (`flexitrack://reset-password`).

---

## 🛠️ Technology Stack

| Component | Technology |
| :--- | :--- |
| **Framework** | Flutter (Dart SDK `^3.11.0`) |
| **State Management** | Provider (`provider: ^6.1.5+1`) |
| **Local Database** | SQLite (`sqflite: ^2.4.2`) |
| **Cloud Database & Auth** | Supabase Flutter (`supabase_flutter: ^2.4.0`) |
| **Monetization & Billing** | RevenueCat (`purchases_flutter: ^10.2.3`), AdMob (`google_mobile_ads: ^7.0.0`) |
| **Data Visualization** | `fl_chart: ^1.1.1` |
| **Avatar Rendering** | DiceBear API (`dice_bear: ^1.0.2`) |
| **Deep Links** | `app_links: ^6.4.0` |
| **Local Notifications** | `flutter_local_notifications: ^21.0.0` |
| **Background Tasks** | `workmanager: ^0.9.0` |

---

## 📁 Directory Structure

```text
FlexiTrack/
├── assets/                  # Icons, app branding, splash screen assets
├── env/                     # Environment configuration (Envied)
├── lib/
│   ├── main.dart            # Main entrypoint, initialization, and root layout
│   ├── models/              # Data models (Tracker, Entry, UserProfile, ShopItem, Goal, etc.)
│   ├── providers/           # Global state management (AppState)
│   ├── screens/             # 13 application screens (Home, Profile, Analysis, Settings, etc.)
│   ├── services/            # Decoupled core services (Database, Sync, AI, Purchases, Ad, Shop, etc.)
│   ├── utils/               # Themes, styling, constants, error mappers, avatar assets
│   └── widgets/             # Reusable UI components, cards, modals, custom painted backgrounds
├── android/                 # Android native project & release keystore
├── ios/                     # iOS native project & Xcode configurations
├── codemagic.yaml           # CI/CD automated build pipeline
├── pubspec.yaml             # Flutter package manifest & dependencies
├── app-flow.md              # Technical architecture & complete workflow document
├── handoff.md               # Complete developer handoff documentation
└── signup_diagnosis.md      # Supabase & Google OAuth setup & diagnostic guide
```

---

## 🚀 Getting Started

### Prerequisites
* Flutter SDK `3.11.0` or higher
* Android SDK (API 21+) / Xcode 14+ for iOS
* Supabase project with `trackers`, `entries`, `categories`, `profiles`, `shop_items`, `user_purchases`, and `system_broadcasts` tables configured.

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

Copyright © 2026 FlexiTrack. All rights reserved.
