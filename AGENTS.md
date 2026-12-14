# AGENTS.md

This file provides guidance to Codex (Codex.ai/code) when working with code in this repository.

## What is knook?

A privacy-first, open-source macOS menu bar app that reminds users to take screen breaks. All data stays on-device — no accounts, telemetry, or cloud syncing. Built with SwiftUI as a native MenuBarExtra.

## Build Commands

```bash
./build.sh 		       #  Build and verify changes without Xcode (requires Command Line Tools, pins the SDK)
swift build          # Only with a full Xcode toolchain; fails under Command Line Tools
swift test           # Run all tests
swift run            # Run the app
swift test --filter CoreTests.BreakSchedulerTests      # Run a single test class
swift test --filter CoreTests.BreakSchedulerTests/testBreakInitiatesAfterWorkInterval  # Single test
```

Environment: `KNOOK_FORCE_ONBOARDING=1 swift run` to force the onboarding flow during development.

## Architecture

**Two-target Swift Package** (Swift 6 strict concurrency, macOS 13+):

- **Core** (library) — Pure business logic with no UI. All schedulers, engines, models, and persistence live here. Prefer adding logic here over AppShell for testability.
- **AppShell** (executable) — SwiftUI shell, views, and window coordination. Depends on Core.

**Key components and data flow:**

- `AppModel` (@MainActor) is the single source of truth. It orchestrates all engines via a 1Hz timer tick and system wake events.
- `BreakScheduler` is a state machine managing break timing, reminders, skip policies, postpone, idle reset, and office hours. Returns immutable `Snapshot` structs describing state transitions.
- `SettingsStore` persists `AppSettings` as versioned JSON to `~/Library/Application Support/knook/settings.json` and migrates legacy data from `~/Library/Application Support/nook/settings.json` and `~/Library/Application Support/Nook/settings.json` on load.
- `AppWindowCoordinator` dispatches all transient windows (reminder panels, break overlays, wellness reminders, hints) and prevents stacking conflicts.
- `ActivityMonitor` detects idle time via `CGEventSource`.
- `WellnessReminderEngine` and `ContextualEducationEngine` run independently from the break scheduler.

## CI

GitHub Actions runs `swift test` on macOS 15 with latest Xcode.
