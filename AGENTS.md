# Project Constitution: Flutter & Multiplatform Ecosystem

## Tech Stack & Core Architecture
- **Language**: Dart 3.x+ with null safety, sealed classes, pattern matching, records.
- **Framework**: Flutter 3.x+ (Android, iOS, Web, Desktop).
- **Architecture**: Clean Architecture (Presentation, Domain, Data layers).
  - Presentation: Dumb widgets, controllers/notifiers for business logic.
  - Domain: Immutable entities, repository interfaces.
  - Data: Concrete repositories, SQLite / sqflite drivers, Supabase API client.
- **Persistence**: Offline-first via local SQLite, synchronized with Supabase PostgreSQL.

## UI Craft & Design Tokens
- Strict 8dp grid spacing (`4, 8, 12, 16, 24, 32, 48`).
- Zero tolerance for layout overflow errors (`RenderFlex overflowed`). Always guard text with `FittedBox.scaleDown`, `TextOverflow.ellipsis`, and flexible wrappers.
- Use `const` constructors on all immutable widgets to optimize rebuild trees.
- Keep UI fluid and responsive across screen sizes using `LayoutBuilder` and `OrientationBuilder`.

## State & Memory Management
- Dispose all controllers (`TextEditingController`, `AnimationController`, `ScrollController`, `StreamSubscription`) in `dispose()`.
- Isolate frequently animating subtrees with `RepaintBoundary`.
- Prefer lazy loading (`ListView.builder`, `CustomScrollView` with slivers).

## Git & Quality Workflow
- Write descriptive conventional commits: `feat(scope): ...`, `fix(scope): ...`.
- Run `flutter analyze` and verify zero errors before committing.
 ## Permisions
 - Do not ask for permissions to access/edit/view any files or folders inside and outside of C:\Users\Kian\Desktop\FLEXITRACK\FlexiTrack
 - Do not ask for permissions to run any commands
 