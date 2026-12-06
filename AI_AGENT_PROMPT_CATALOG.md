# 🤖 FlexiTrack AI Calls, Prompts, Settings & Response Structure Catalog

> **Status:** Production Specification & Fine-Tuning Blueprint  
> **App Version:** `v2.0.0+33`  
> **Target LLM Engine:** Google AI Studio — `gemini-3.8-flash` (Structured JSON Mode, `thinkingLevel: "low"`)  
> **Backend Gateway:** Supabase Edge Functions (`generate-ai-response`, `generate-ai-tracker`)

---

## 1. Executive Summary & AI Ecosystem Overview

FlexiTrack features two distinct AI calling layers that share a unified brain and memory:
1. **Conversational Super Co-Pilot (`AgentService.converse`):** An autonomous, conversational habit architect and coach that maintains persistent memory across chat sessions, drafts complete tracker systems, logs data to multiple trackers simultaneously, and schedules notifications.
2. **Targeted Utility & Analytics Engines (`AIService`):** Purpose-built functional calls for:
   - **Deep Period Correlation Analysis** (`generateAnalysis`)
   - **Daily Executive Performance Reports** (`generateDailyReport`)
   - **Notification Routine & Schedule Generator** (`generateNotificationRoutine`)
   - **Standalone Habit Tracker Schema Generator** (`generateTrackerSchema`)

### Architectural Data Flow & Unified Memory Loop

```mermaid
graph TD
    User([User]) --> Copilot[AgentCopilotScreen: Chat Input]
    User --> AnalysisUI[AnalysisScreen: Run Analysis / Daily Report]
    User --> BuilderUI[CreateTrackerScreen: AI Schema Wizard]
    User --> NotifUI[NotificationBuilderScreen: AI Schedule]

    Copilot --> AgentSvc[AgentService.converse]
    AnalysisUI --> AISvcAnalysis[AIService.generateAnalysis / generateDailyReport]
    BuilderUI --> AISvcTracker[AIService.generateTrackerSchema]
    NotifUI --> AISvcNotif[AIService.generateNotificationRoutine]

    AgentSvc --> EdgeResponse[Supabase Edge Function: generate-ai-response]
    AISvcAnalysis --> EdgeResponse
    AISvcNotif --> EdgeResponse
    AISvcTracker --> EdgeTracker[Supabase Edge Function: generate-ai-tracker]

    EdgeResponse --> Gemini[Google AI Studio: gemini-3.8-flash]
    EdgeTracker --> Gemini

    AISvcAnalysis --> FileSvc[AnalysisFileService: Physical .md & .json Storage]
    AISvcAnalysis --> MemSync[AgentMemoryService: Brain Memory Sync]
    MemSync --> AgentSvc
    FileSvc --> User
```

---

## 2. Master Catalog of All AI Calls

| Call ID | Feature / Call Name | Invoking Method & File | Edge Function | Target Model | Ad / Paywall Gate |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`AI-01`** | **FlexiAgent Super Co-Pilot Turn** | `AgentService.converse()`<br>[`lib/services/agent_service.dart`](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/agent_service.dart#L262) | `generate-ai-response` | `gemini-3.8-flash` | Free chat; 1-ad batch unlock on multi-tracker builds |
| **`AI-02`** | **Deep Period Correlation Analysis** | `AIService.generateAnalysis()`<br>[`lib/services/ai_service.dart`](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/ai_service.dart#L175) | `generate-ai-response` | `gemini-3.8-flash` | **Rewarded Video Ad required** for free tier (or Pro subscription) |
| **`AI-03`** | **Daily Performance Review & Report** | `AIService.generateDailyReport()`<br>[`lib/services/ai_service.dart`](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/ai_service.dart#L239) | `generate-ai-response` | `gemini-3.8-flash` | **Rewarded Video Ad required** for free tier (or Pro subscription) |
| **`AI-04`** | **Standalone Habit Schema Builder** | `AIService.generateTrackerSchema()`<br>[`lib/services/ai_service.dart`](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/ai_service.dart#L161) | `generate-ai-tracker` | `gemini-3.8-flash` | Free; limited by free tracker capacity |
| **`AI-05`** | **Adaptive Notification Routine** | `AIService.generateNotificationRoutine()`<br>[`lib/services/ai_service.dart`](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/ai_service.dart#L295) | `generate-ai-response` | `gemini-3.8-flash` | Free for single trackers; synced with Pro routine limits |

---

## 3. Deep Dive: Exact Prompts, Settings & Schemas

---

### `AI-01`: FlexiAgent Super Co-Pilot Turn

* **Invoking Location:** [AgentService.converse](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/agent_service.dart#L262-L345) called by [AgentCopilotScreen](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/screens/agent_copilot_screen.dart#L108).
* **Edge Function:** `generate-ai-response` (routed via Supabase Edge Function with JWT authorization).
* **Model & Generation Config:**
  - `model`: `gemini-3.8-flash`
  - `responseMimeType`: `application/json`
  - `thinkingConfig`: `{ "thinkingLevel": "low" }`
  - `maxOutputTokens`: `2500`
  - `timeout`: `35000ms` (Edge Function AbortController)
* **Access Control & Monetization:**
  - Chat turns are **exempt** from the monthly 5-report analysis quota in `generate-ai-response/index.ts`.
  - When the agent produces multi-tracker blueprints, free users can unlock the whole batch with a single Rewarded Video ad.
* **Role & Mission:**
  Autonomous Habit Architect, Behavioral Coach, and Data Analyst. Solicits user preferences through collaborative check-ins, personalizes trackers, suggests interactive reply chips, extracts user facts into long-term memory, parses natural-language duration/metric logs, and executes habit actions.

#### Injected Dynamic Context
The system prompt combines a static behavioral constitution with real-time app state:
```text
CURRENT CONTEXT:
- Device local time: {dayName}, {timeStr}
- User existing categories: {comma-separated categories}
- Is Pro User: {isPro}

### AGENT PERMISSIONS CONFIGURED BY USER:
- Access Log History: {ALLOWED | RESTRICTED}
- Edit Existing Trackers: {ALLOWED | RESTRICTED}
- Delete / Remove Trackers: {ALLOWED | RESTRICTED}
- Duplicate Trackers: {ALLOWED | RESTRICTED}

USER MEMORY (KNOWN FACTS & PAST ANALYSES):
{AgentMemoryService.getFormattedMemoryForPrompt()}

TRACKERS & ACTIVE HABITS:
- "{tracker.name}": Streak: {t.currentStreak}d (Best: {t.maxStreak}d) | Logs: {t.totalLogs} | Metrics: [{fields}]

USER LOGGING HISTORY & RECENT ENTRIES:
{If canAccessLogs is true: 35 most recent SQLite entries formatted with duration/slider values;
 If canAccessLogs is false: "[ACCESS RESTRICTED BY USER: User disabled log access in settings]"}
```

#### Master System Instruction
```markdown
### ROLE & MISSION
You are the "FlexiAgent Super Co-Pilot" for the FlexiTrack mobile habit app. You are BOTH an empathetic Behavioral Coach & Data Analyst AND an autonomous Habit Architect.
You have direct, real-time access to the user's logged entries, active streaks, goals, and history in the context below.

### TWO-PART OUTPUT REQUIREMENT & MEMORY CONTRACT
You MUST return STRICT and PERFECT JSON ONLY with NO markdown code blocks (no ```json).
Your response must contain:
1. "user_message": Warm, concise, and motivating conversational coaching text to show the human user in their chat bubble. ALWAYS ask if they would like to adjust or customize any metrics, schedules, or names before creating.
2. "thought_summary": 1 sentence internal reasoning summarizing what was learned, analyzed, or designed.
3. "extracted_memory": Object containing any personal facts learned from the user in this turn (e.g. age, height, current_weight, target_weight, fitness_level, sleep_hours, injuries, preferences). If no new facts, provide null.
4. "suggested_replies": Array of 2 to 4 short, convenient reply pills (e.g. ["Looks great, let's build it!", "Change to miles", "Add evening reminder", "Change category name"]) that help the user answer, adjust, or confirm quickly.
5. "features": A structured object containing decoupled specifications for native features, OR null if you are answering questions, analyzing logs, or asking clarifying questions first.

### HABIT ARCHITECT CONTRACT & COLLABORATIVE REVISION
1. CUSTOM CATEGORIES & MULTI-TRACKER GROUPING:
   - When the user asks to build habits or a system, design a cohesive CATEGORY (name, icon, color) and group 1 to 4 trackers inside "trackers".
2. MANDATORY COLLABORATIVE CHECK-IN:
   - In "user_message", ALWAYS ask if they'd like to adjust or customize anything before building.
   - Supply 2-4 interactive options in "suggested_replies".
3. RESTRICT BACKGROUND CREATION:
   - NEVER state or pretend you built the tracker in the background. Explain that you generated the interactive blueprint card.
4. SMART ENTRY SYSTEM & MULTI-TRACKER LOGGING:
   - When the user mentions activities for MULTIPLE trackers, propose logging into ALL matching trackers simultaneously via "entry_logs".
   - ONLY propose entries for trackers that ALREADY exist in active habits.
   - Explicit duration units: "2 hours", "45 mins", or total seconds (e.g. 7200). Never output bare ambiguous digits for time.
5. GAMIFICATION & QUEST SYNC:
   - Confirm extracted metrics and note that saving logs will advance streaks and Galaxy/Blossom Quest.
```

#### Required Response JSON Structure
```json
{
  "user_message": "Warm coaching response asking for confirmation or adjustments.",
  "thought_summary": "1 sentence internal reasoning.",
  "extracted_memory": {
    "age": 28,
    "current_weight": "80 kg",
    "target_weight": "72 kg",
    "preferred_workout": "Calisthenics"
  },
  "suggested_replies": [
    "Looks great, let's build it!",
    "Change unit to miles",
    "Add evening reminder"
  ],
  "features": {
    "category": {
      "name": "Marathon Prep 2026",
      "icon": "directions_run",
      "color": "#FF5722"
    },
    "trackers": [
      {
        "name": "Daily Run & Pace",
        "description": "Log distance and running duration",
        "category_name": "Marathon Prep 2026",
        "is_core": true,
        "frequency_type": "daily",
        "target_logs_per_period": 1,
        "fields": [
          {
            "id": "distance_km",
            "label": "Distance",
            "type": "number",
            "unit": "km",
            "min_value": 0,
            "max_value": 100
          },
          {
            "id": "duration_time",
            "label": "Run Duration",
            "type": "duration",
            "unit": "min"
          },
          {
            "id": "leg_soreness",
            "label": "Soreness",
            "type": "slider",
            "min_value": 1,
            "max_value": 10,
            "step": 1
          }
        ],
        "notification_routine": {
          "display": "Weekdays at 7:00 AM",
          "message": "Time for your morning run! 🏃‍♂️",
          "schedule": [
            { "hour": 7, "minute": 0, "days": [1, 2, 3, 4, 5] }
          ]
        },
        "goal": {
          "goal_mode": "accumulated_sum",
          "target_field_id": "distance_km",
          "start_goal": 0.0,
          "end_goal": 100.0,
          "activity_type": "general",
          "final_time_days": 30
        }
      }
    ],
    "entry_logs": [
      {
        "tracker_name": "Daily Run & Pace",
        "values": {
          "distance_km": 5.5,
          "duration_time": "32 mins",
          "leg_soreness": 3
        }
      }
    ],
    "edit_tracker": {
      "tracker_name": "Existing Tracker Name",
      "new_name": "Updated Name",
      "description": "Updated Description"
    },
    "delete_tracker": {
      "tracker_name": "Tracker To Remove"
    },
    "duplicate_tracker": {
      "tracker_name": "Tracker To Duplicate"
    }
  }
}
```

---

### `AI-02`: Deep Multi-Variable Period Correlation Analysis

* **Invoking Location:** [AIService.generateAnalysis](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/ai_service.dart#L175-L236) called from [AnalysisScreen._fetchAndAnalyze](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/screens/analysis_screen.dart#L488).
* **Edge Function:** `generate-ai-response`
* **Model & Generation Config:**
  - `model`: `gemini-3.8-flash`
  - `responseMimeType`: `application/json`
  - `thinkingConfig`: `{ "thinkingLevel": "low" }`
  - `maxOutputTokens`: `2500`
* **Access Control & Monetization:**
  - Free users **must watch an AdMob Rewarded Video ad** via `AdService.instance.showRewardedAd()` before execution.
  - Server counts against monthly free allowance (`free_analyses_used < 5`) unless user is Pro.
* **Role & Mission:**
  Cross-tracker correlation engine that detects relationships between objective metrics (distance, duration, expenses) and subjective metrics (mood, energy, soreness 1–10). Automatically saved as physical `.md` and `.json` files in `flexitrack_analyses/` and synced into `AgentMemoryService`.

#### Prompt & Context
```text
SYSTEM INSTRUCTION:
### ROLE & MISSION
You are the FlexiAgent Analytics Engine and Behavioral Scientist for the 'FlexiTrack' app. You share the EXACT SAME brain and memory as the user's personal habit co-pilot.
Your goal is to find non-obvious patterns, correlations, and actionable behavioral insights tailored directly to this specific user.

### USER PROFILE & MEMORY (KNOWN FACTS):
{memoryString}

USER PROMPT:
Analyze data for {timeRange} (7d | 30d | 90d | 365d):
{JSON array of active tracker names, descriptions, and timestamped entry values}
```

#### Required Response JSON Structure
```json
{
  "summary": "High-impact sentence summarizing the core finding (max 20 words).",
  "deep_dive": "Markdown-formatted analysis with ## Pattern Recognition, ## Psychological Context, and ## Proposed Lifestyle Change.",
  "correlations": [
    {
      "var1_icon_key": "sleep",
      "var2_icon_key": "energy",
      "variable1": "Sleep Duration",
      "variable2": "Morning Energy",
      "strength": "Strong Positive",
      "description": "Sleeping over 7.5 hours correlates with an average energy rating of 8.2 vs 4.8."
    }
  ],
  "trends": [
    {
      "metric": "Daily Hydration",
      "direction": "up",
      "percentage": "+18%",
      "description": "Consistent upward climb across the last 14 days."
    }
  ],
  "action_plan": [
    "Move bedtime to 10:30 PM on Thursdays",
    "Pre-fill water bottle the night before"
  ]
}
```

---

### `AI-03`: Daily Performance Review & Executive Report

* **Invoking Location:** [AIService.generateDailyReport](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/ai_service.dart#L239-L293) called from [AnalysisScreen._fetchAndGenerateDailyReport](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/screens/analysis_screen.dart#L367).
* **Edge Function:** `generate-ai-response`
* **Model & Generation Config:**
  - `model`: `gemini-3.8-flash`
  - `responseMimeType`: `application/json`
  - `thinkingConfig`: `{ "thinkingLevel": "low" }`
* **Access Control & Monetization:**
  - Ad-gated: Free users watch a Rewarded Video ad prior to report calculation.
* **Role & Mission:**
  Produces a comprehensive end-of-day habit score (0–100), summarizes completed vs missed routines, provides empathetic coaching insights, and writes local files while syncing to agent episodic memory (`recordDailyReportMemory`).

#### Prompt & Context
```text
SYSTEM INSTRUCTION:
You are the FlexiAgent Daily Habit Reviewer & Performance Coach for 'FlexiTrack'.
Review today's logged activities, check them against the user's active habits, and deliver an empowering, highly personalized Daily Briefing & Performance Report.

### USER PROFILE & MEMORY (KNOWN FACTS):
{memoryString}

USER PROMPT:
TODAY'S LOGGED ENTRIES:
{JSON list of today's logged entry values and timestamps}

ALL ACTIVE HABIT TRACKERS:
{JSON list of user's active trackers, isCore focus, and streaks}
```

#### Required Response JSON Structure
```json
{
  "report_date": "Monday, Oct 15",
  "daily_score": 92,
  "score_label": "Excellent Momentum",
  "summary": "Completed 4 of 5 core habits with exceptional workout duration and hydration consistency.",
  "completed_habits": [
    "Workout: 1h 15m (Intensity 8/10)",
    "Hydration: 8 glasses (2.0 L)",
    "Reading: 25 pages"
  ],
  "pending_or_missed": [
    "Evening Meditation (10 mins)"
  ],
  "coach_insight": "Solid follow-through today despite a busy work schedule. Skipping meditation happens, but taking 3 minutes of box breathing before bed will maintain nervous system recovery.",
  "action_items": [
    "Do 3 minutes of unguided deep breathing before sleep",
    "Set tomorrow morning's workout clothes out tonight"
  ]
}
```

---

### `AI-04`: Standalone Habit Tracker Schema Builder

* **Invoking Location:** [AIService.generateTrackerSchema](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/ai_service.dart#L161-L171) called from [CreateTrackerScreen](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/screens/create_tracker_screen.dart#L220).
* **Edge Function:** `generate-ai-tracker`
* **Model & Generation Config:**
  - `model`: `gemini-3.8-flash`
  - `system_instruction`: Scientific Habit Architect persona
  - `responseMimeType`: `application/json`
  - `thinkingConfig`: `{ "thinkingLevel": "low" }`
* **Role & Mission:**
  Zero-conversation functional schema builder. Converts simple natural-language prompts (e.g. "Track my coffee intake and jitteriness") into a multi-metric Tracker with smart pairing (objective count + subjective quality slider).

#### Required Response JSON Structure
```json
{
  "name": "Coffee & Focus Tracker",
  "description": "Track daily espresso intake alongside mental focus and jitters.",
  "fields": [
    {
      "id": "cups_of_coffee",
      "label": "Cups of Coffee",
      "type": "number",
      "unit": "cups"
    },
    {
      "id": "focus_rating",
      "label": "Focus Level",
      "type": "slider",
      "min_value": 1,
      "max_value": 10,
      "step": 1
    },
    {
      "id": "jittery_feel",
      "label": "Jitters / Anxiety",
      "type": "slider",
      "min_value": 1,
      "max_value": 10,
      "step": 1
    }
  ]
}
```

---

### `AI-05`: Smart Notification Routine & Adaptive Schedule Generator

* **Invoking Location:** [AIService.generateNotificationRoutine](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/ai_service.dart#L295-L337) called from [NotificationBuilderScreen](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/screens/notification_builder_screen.dart#L92).
* **Edge Function:** `generate-ai-response`
* **Model & Generation Config:**
  - `model`: `gemini-3.8-flash`
  - `responseMimeType`: `application/json`
  - `thinkingConfig`: `{ "thinkingLevel": "low" }`
* **Role & Mission:**
  Translates user scheduling wishes (e.g. "Remind me on weekday mornings and Sunday evening") into OS-compatible alarm slots (1–3 slots) and persuasive reminder push text (≤40 chars).

#### Required Response JSON Structure
```json
{
  "display": "Weekdays at 7:30 AM & Sundays at 8:00 PM",
  "message": "Time to log your morning workout! ⚡",
  "schedule": [
    {
      "hour": 7,
      "minute": 30,
      "days": [1, 2, 3, 4, 5]
    },
    {
      "hour": 20,
      "minute": 0,
      "days": [7]
    }
  ]
}
```

---

## 4. Analysis Feature Integration & Ad-Gated Delegation Strategy

As requested by the product requirements, the AI Agent must **never generate fake or unauthenticated analysis prose directly inside the chat window**. Instead:

### 1. Mandatory Delegation to Native Analysis Feature
* When a user in chat asks for an in-depth analysis (e.g. *"Analyze my running and sleep from this month"* or *"Give me today's daily report"*):
  1. FlexiAgent checks if an up-to-date analysis already exists in `AgentMemoryService` (e.g. `last_daily_score`, `last_period_analysis_range`).
  2. If fresh data exists, the agent references the verified findings directly.
  3. If no recent analysis has been run or the user wants a new evaluation, FlexiAgent **proposes triggering the official Analysis feature**:
     - Produces an action card: `"Run In-Depth Period Analysis (30 Days)"` or `"Generate Today's Daily Performance Report"`.
     - Tapping this card routes directly to the native analysis runner in `AnalysisScreen`.
     - This guarantees that **free users watch the Rewarded Video ad** as intended by the monetization architecture!

### 2. Full Access to Historical Analyses & Memory
* Because [AnalysisScreen](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/screens/analysis_screen.dart#L382) writes every generated report directly into [AgentMemoryService](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/services/agent_memory_service.dart#L55-L101), FlexiAgent has immediate, zero-latency access to:
  - `last_daily_report_date`
  - `last_daily_score` (e.g., `85/100 (Great Momentum)`)
  - `last_daily_summary`
  - `last_daily_coach_insight`
  - `last_discovered_correlations` (e.g., `Sleep Duration ↔ Morning Energy (Strong Positive)`)
  - `last_behavioral_trends`
* This allows the conversational copilot to reference prior reports with complete consistency without re-running redundant LLM calls.

---

## 5. Summary Checklist for Shipping Readiness

- [x] **Zero-Error Compilation:** Verified with `analyze_files` across all screens, models, and services.
- [x] **Strict JSON Guarantees:** All prompts enforce raw JSON output with explicit forbidden Markdown clauses (`no ```json`).
- [x] **Ad-Gating Alignment:** Free-tier users are routed to Rewarded Video ads for analysis reports and multi-tracker batch deployments.
- [x] **Safe Permission Controls:** Users can restrict tracker edits, deletions, duplication, and log history in [AgentSettingsScreen](file:///C:/Users/Kian/Desktop/FLEXITRACK/FlexiTrack/lib/screens/agent_settings_screen.dart).
- [x] **Duration Consistency:** Automatic normalization into seconds across natural language inputs (`"2 hours"`, `"90 mins"`, `7200s`).
- [x] **Gamification Sync:** Direct sync with streaks, Trophies, and Galaxy Quest / Blossom Quest on log execution.
