# 🚀 FlexiTrack Update Technical Brief & Asset Generation Guide

> **Release Target:** `v2.0.0+33`  
> **Codename:** *Felix Super Co-Pilot & Brain Memory Engine (AI Architecture v2.0)*  
> **Target Audience:** Engineering, Product, Marketing, and Autonomous Asset/Design Agents  
> **Repository Context:** `c:\Users\Kian\Desktop\FLEXITRACK\FlexiTrack`  
> **Date:** October 2026  

---

## 1. Executive Summary & Value Proposition

**FlexiTrack** evolves from a customizable habit tracker into an **autonomous AI habit architect and behavioral performance coach**. Powered by fine-tuned Google Gemini 3.8 Flash and Claude Haiku models, an offline-first SQLite episodic memory brain, physical device file persistence, and an ad-gated multi-variable correlation engine, FlexiTrack turns passive personal tracking into proactive, contextual life design.

### Key Value Pillars for Messaging & Assets
1. **Meet Felix — Your Super Co-Pilot:** An empathic AI habit architect who doesn't just chat, but actively designs full tracker ecosystems, configures reminder routines, extracts personal preferences, and adapts through 2-turn proactive discovery.
2. **Episodic Brain Memory & Teleported AI Knowledge:** Felix remembers user milestones, injuries, diet targets, and past performance scores across conversations, with full transparency and user privacy controls.
3. **Physical Analysis File Persistence:** AI reports are no longer ephemeral chat bubbles; they are compiled into physical `.md` and `.json` documents stored directly on device, shareable offline.
4. **Gamified Habit Ecosystem:** 9-layer custom vector Avatar Studio, Trophy Road milestones, and curated themes (including the animated *Blossom Pink 🌸* engine with falling cherry blossoms).
5. **1-Ad Batch System Unlock:** High-converting, frictionless monetization allowing free users to unlock complete AI-architected multi-tracker suites with a single rewarded ad.

---

## 2. Technical Architecture & Changelog (Under the Hood)

```mermaid
graph TD
    User([User Prompt / Touchpoint]) --> AgentUI[AgentCopilotScreen / Chat UI]
    AgentUI --> AgentService[AgentService - XML Prompt Engine v2.0]
    AgentService --> Gemini[Supabase Edge Functions / Gemini 3.8 Flash]
    Gemini --> AgentPlan[AgentActionPlan & Extracted Memory]
    AgentPlan --> MemoryService[AgentMemoryService / SQLite agent_memories]
    AgentPlan --> AgentExecutor[AgentExecutor - Atomic Multi-Action Engine]
    AgentExecutor --> SQLite[(Local SQLite DB)]
    AgentExecutor --> CloudSync[Supabase Sync Engine]
    AgentUI --> AnalysisEngine[AnalysisScreen & Daily Report]
    AnalysisEngine --> AnalysisFiles[AnalysisFileService / Physical .md & .json]
    AnalysisFiles --> MemoryService
```

### A. Fine-Tuned AI XML Prompt Engine (v2.0)
* **Model Routing:** Supabase Edge Function `generate-ai-response` routed to `gemini-3.8-flash` with `thinkingLevel: low`, temperature `0.2`, and strict `application/json` output contract.
* **Token Optimization:** Dynamic prompt contexts compacted from bulky JSON trees into tight, scannable XML blocks (`<system_identity>`, `<active_trackers>`, `<verified_analyses>`, `<recent_logs>`), cutting turn token consumption by **40% to 60%** while accelerating inference time.
* **Proactive 2-Turn Discovery Flow:** The agent conducts brief, empathic requirement gathering before generating habit plans, asking users if they wish to customize metrics, schedules, or names.
* **Pre-Build Customizer & Bubbly Category Chips:** Users can interactively modify tracker names, metrics, and categories in real-time inside the chat sheet before execution.

### B. Single-Call Multi-Action Execution (`AgentExecutor`)
* Executes complex multi-step routines in a single atomic transaction:
  * Creates custom categories with curated color palettes.
  * Builds multiple trackers with custom units, field types, and icons.
  * Configures scheduled local notification alarms (`NotificationService`).
  * Logs immediate check-in entries and updates habit goals.
* **1-Ad Batch Unlock:** Free users unlock an entire AI-generated multi-tracker stack with a single rewarded video ad (`AdService.instance.showRewardedAd`), bypassing individual paywalls.

### C. Persistent Episodic Memory & Privacy Dashboard
* **Fact Extraction:** Automatically extracts key facts (`target_weight`, `preferred_workout_time`, `diet_allergies`, `budget_limits`) and persists them to SQLite `agent_memories` with Supabase cloud backup.
* **Agent Settings & Teleported Memory Screen (`AgentSettingsScreen`):** Full user transparency dashboard allowing users to inspect, export, or wipe AI memories, and toggle permissions (`canEditTrackers`, `canDeleteTrackers`, `canDuplicateTrackers`, `canAccessLogs`).

### D. Physical Analysis File Persistence & Brain Sync (`AnalysisFileService`)
* Analysis reports and Daily Reports are saved directly to device storage under `flexitrack_analyses/` as standard `.md` and `.json` documents.
* Users can view, copy, open, and share these files across other apps (`share_plus`).
* Verified analysis scores, top trends, and correlations are indexed into `AgentMemoryService` so Felix cites verified historical data in future conversations.

### E. Executive Briefing UI in Chat & Analysis Screen Fixes
* **Markdown Rich Rendering:** Upgraded from raw asterisks and code dumps to `MarkdownBody` with custom typography, inline monospace chips, and styled bullet lists.
* **Analysis Briefing Card:** Custom executive card in chat featuring gradient header, score badge, Key Synthesis callout, Top Trend indicator, Statistical Correlation badge, and direct button `[📊 Open Full Analytics Breakdown ↗]`.
* **Felix Cognitive Stages & Micro-Animations (`felix_animations.dart`):**
  * **Thinking Wave (`FelixThinkingIndicator`):** Breathing avatar glow, rotating sparkle icon, and 3-dot staggered bouncing wave with live thought text.
  * **Evaluating Orb (`FelixEvaluatingOrb`):** Hero pulsating gradient sphere with ripple wave animations used in Daily Report evaluation and period trends analysis.
  * **Ambient Heartbeat Pulse (`FelixAmbientPulse`):** Subtle 2.4s breathing glow on the docked Floating Action Button and chat headers.
  * **Organic Message Entrance (`FelixMessageEntrance`):** Smooth 320ms slide-up & fade transition for newly delivered messages.
  * **System Architecting Modal (`FelixBuildingDialog`):** Beautiful loading dialog when batch-building trackers, categories, and alarms.
* **Zero-Overflow & Safe Area Clearance:** All bottom navigation bars and floating Felix action buttons now have `120dp + safeArea.bottom` scroll clearance across `AnalysisScreen`, `HomeScreen`, and `ProfileScreen`.

### F. Creator Attribution Engine (`AcquisitionService`)
* Free, first-touch acquisition attribution utilizing the Google Play Install Referrer API.
* Seamlessly links first-touch attribution across anonymous installs and subsequent email/Google authenticated accounts via Supabase `acquisition_attribution`.

---

## 3. Screen Inventory & Visual Highlights for Asset Creation

When generating promotional assets, screenshots, or feature graphics, prioritize these 5 flagship screens:

| # | Screen Name / Target File | Core Visual Hooks to Highlight | Key Badges / Micro-UI |
|---|---|---|---|
| **1** | **Felix Super Co-Pilot**<br>`lib/screens/agent_copilot_screen.dart` | • Gradient avatar with sparkle icon (`Icons.auto_awesome`)<br>• Executive Briefing card with amber Key Synthesis & green Top Trend<br>• Bubbly category selector chips<br>• Interactive Suggested Reply pills | `CO-PILOT` purple capsule badge<br>`[⚡ Batch Build System]` button<br>`[📊 Open Full Analytics Breakdown ↗]` |
| **2** | **AI Daily Performance Report**<br>`lib/screens/analysis_screen.dart` | • Circular performance score ring (e.g. `62 - Needs Focus` or `94 - Peak Flow`)<br>• Completed (2) vs Pending (4) habit pills<br>• "Felix Coaching Feedback" card<br>• "Recommendations & Next Steps" action checklist | Calendar date pill (`Thursday, Oct 15`)<br>Share button (`Icons.share`)<br>`Physical .md Export` badge |
| **3** | **Interactive Dashboard**<br>`lib/screens/home_screen.dart` | • Edge-to-edge Gamified Quest Progress card<br>• Horizontal category filter tabs with dynamic count badges<br>• Habit cards with active streak flames (`🔥 14 days`)<br>• Quick-log floating drawer | `🚀 Quest Progress Advanced!` banner<br>Docked floating Felix action button |
| **4** | **AI Memory & Permissions Hub**<br>`lib/screens/agent_settings_screen.dart` | • "Teleported AI Brain Memory" cards<br>• Granular permission switches (Log Access, System Mutations)<br>• Clean privacy-first design | `Private & Encrypted` tag<br>`Delete Memory` trash pill |
| **5** | **Avatar Studio & Galaxy Quest**<br>`lib/screens/profile_screen.dart` | • 9-layer custom vector avatar with cyber visor accessory<br>• Galaxy Quest milestone road (Bronze, Silver, Gold trophies)<br>• Coins & Level progression bar | `👑 PRO Member` gold badge<br>`🏆 1,450 Trophies` |

---

## 4. Design Tokens & Visual Style Guide for Asset Creation

Asset generation tools and design agents should adhere strictly to the following color palette and styling tokens:

### A. Primary Palette & Brand Gradients
```json
{
  "FelixCoPilotGradient": {
    "start": "#6C5CE7",
    "end": "#FF7675",
    "angle": "135deg",
    "description": "Used for Felix avatar, AI callout banners, and primary CTA glow"
  },
  "BrandBlue": {
    "primary": "#0050D4",
    "lightSurface": "#F5F7F9",
    "darkSurface": "#0F172A",
    "cardSurface": "#FFFFFF"
  },
  "BlossomPinkTheme": {
    "primary": "#FF528E",
    "secondary": "#FF85A7",
    "background": "#FFF0F3",
    "textDark": "#4A1525",
    "description": "Used for aesthetic screenshots featuring falling sakura petals"
  },
  "SemanticAccents": {
    "amberSynthesis": "#FFA116",
    "mintTrend": "#00B894",
    "cyanCorrelation": "#0984E3",
    "coralWarning": "#FF7675",
    "goldTrophy": "#FFD700"
  }
}
```

### B. Typography & Micro-Styling
* **Font Family:** `Outfit` (Headings & Bold Badges), `Inter` (Body & Coaching Feedback), `Fira Code` / Monospace (Data points, metrics, file names).
* **Card Surface Style:** Glassmorphism with subtle 1px border `rgba(255, 255, 255, 0.2)` or `rgba(0, 80, 212, 0.08)` drop shadow.
* **Corner Radius:** Strict `16dp` for metric cards, `20dp` for modals and executive briefing banners, `100dp` for pill chips.

---

## 5. Optimized Copy Hooks & Asset Prompts

Provide these exact prompts and copy hooks to creative / image-generation agents:

### Asset Set A: Google Play & App Store Screenshots (5-Slide Panorama)

* **Slide 1 — The AI Habit Architect:**
  * **Headline:** "Habit Tracking, Reimagined by AI."
  * **Sub-headline:** "Chat with Felix to architect custom routines, habits, and financial logs in seconds."
  * **Visual Focus:** Mockup of `AgentCopilotScreen` showing Felix suggesting a personalized routine with category chips.

* **Slide 2 — Instant Multi-Tracker Systems:**
  * **Headline:** "Build Entire Routines in 1 Tap."
  * **Sub-headline:** "Nutrition, workouts, languages, and budgets—organized into beautiful categories."
  * **Visual Focus:** Mockup of `HomeScreen` with multi-category tabs and vibrant streak counters.

* **Slide 3 — Daily AI Performance Briefings:**
  * **Headline:** "Your Daily Behavioral Score & Coaching."
  * **Sub-headline:** "Actionable feedback, predictive trends, and step-by-step evening recommendations."
  * **Visual Focus:** Mockup of `AnalysisScreen` highlighting the score ring (`62 Needs Focus` or `92 Peak Form`) and Felix Coaching Feedback.

* **Slide 4 — Persistent Brain Memory & Privacy:**
  * **Headline:** "An AI Coach That Actually Remembers."
  * **Sub-headline:** "Offline-first episodic memory with complete user privacy controls and physical file export."
  * **Visual Focus:** Mockup of `AgentSettingsScreen` showing indexed facts with clean toggle switches.

* **Slide 5 — Gamified Quests & Custom Avatars:**
  * **Headline:** "Level Up Your Real Life."
  * **Sub-headline:** "Earn trophies, complete daily quests, and unlock custom vector avatar accessories."
  * **Visual Focus:** Mockup of `ProfileScreen` with 9-layer cyber visor avatar and Galaxy Quest milestone path.

---

### Asset Set B: Store Listing Release Notes (What's New)

#### Play Store / App Store Short Release Notes (500 chars max)
```text
✨ Meet Felix: Your AI Super Co-Pilot!
• Autonomous Habit Architect: Build customized multi-tracker systems via natural chat.
• Daily AI Performance Reports: Get daily scores, behavioral coaching, and actionable evening advice.
• Persistent AI Brain Memory: Felix remembers your goals, habits, and past analyses offline.
• Physical File Export: Save and share comprehensive reports as device .md and .json files.
• UI Polish: Smoother scrolling, zero-overflow layouts, and 1-ad batch system unlock!
```

#### In-App What's New Announcement Banner
```text
🚀 FlexiTrack v2.0.0 (Build 33) is here!
Say hello to Felix, your new AI Super Co-Pilot. Felix can analyze your daily momentum, design complete habit routines, and guide you through multi-variable correlations—all backed by offline-first memory and full privacy controls.
```

---

## 6. Summary for the Asset Agent

When generating image assets (App Store banners, Play Store featured graphics 1024x500, social media launch cards):
1. **Never use generic robot/assistant clipart.** Use the custom Felix identity: a glowing purple-to-salmon gradient circle containing a crisp white multi-point sparkle (`Icons.auto_awesome`).
2. **Anchor UI elements with real data.** Show realistic metrics (e.g., `2,000 kcal`, `170g protein`, `15 min Spanish`, `30 min Deep Work`, `277 TL Transit`) rather than placeholder lorem ipsum.
3. **Emphasize the dual nature:** Deep, clinical analytics on one side (correlations, physical markdown files, score rings) paired with delightful gamification on the other (trophy roads, falling cherry blossoms, custom avatars).

---
*Generated directly from active production codebase state in `c:\Users\Kian\Desktop\FLEXITRACK\FlexiTrack`.*
