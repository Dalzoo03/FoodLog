# FoodLog Foundation Implementation Plan

> **For agentic workers:** Use executing-plans to implement this plan task-by-task. User delegated implementation decisions and execution in this chat.

**Goal:** Build a runnable local diary and a single-restaurant geofencing diagnostic flow.

**Architecture:** SwiftUI views use a main-actor SwiftData store. An app delegate owns location and notification delegates from launch, including background launch. Candidate processing commits before notification reservation; candidates and confirmed visits stay separate.

**Tech Stack:** Swift 5 language mode, SwiftUI, SwiftData, CoreLocation, UserNotifications, XCTest; iOS 17 minimum.

**Spec:** From FoodLog root: docs/product-specs/{01_Product_PRD,04_Geofencing_Spec,05_Data_Architecture,07_QA_Test_Plan}.md.

## Global Constraints

- No source planning document changes. New app lives in IOS/FoodLog.
- No API keys, server, continuous GPS, automatic visit confirmation or destructive store recovery.
- Restaurant name 1–100 characters; memo ≤2,000; no future visits; optional coordinate pair must be finite and within geographic bounds.
- Single monitored restaurant, radius 150m; explicit limitation for this M0/M1 build.
- Notification cooldown 12h, cap 3/local day, quiet hours 22:00–08:00, manual-visit suppression 2h. Reserve attempts durably, including failures.
- Repeated entry merges open sessions/pending candidates; sessions stale after 12h; pending expires after 14d; idempotent confirmation.

## Review Focus

- Relaunch must preserve identity, visit edits and candidate→visit links.
- Persistence failure must roll back and keep user input visible, with no success or notification.
- A stale/removed region and revoked permission must not become a new visit.
- Simulation must be labeled separately and must not masquerade as physical detection.
- Notification taps to deleted/expired items must show a safe message.

### Task 1: Persistence and policy
Files: FoodLog/Models.swift, DiaryStore.swift, CandidatePolicy.swift; FoodLogTests/DiaryStoreTests.swift.
Interfaces: DiaryStore(container:), saveRestaurant(id:name:address:latitude:longitude:), saveVisit(id:restaurantID:visitedAt:memo:now:), receiveEntry(restaurantID:now:simulated:), receiveExit(...), confirm(candidateID:restaurantID:visitedAt:memo:now:), reserveNotification(candidateID:now:calendar:).
- [x] Write tests for invalid input, disk reopen, idempotent saves/confirmation, sessions/expiry, deletion and notification cap/cooldown/quiet/manual suppression.
- [x] Run tests and observe missing implementation, then implement the minimal schema and store.
- [x] Run all store tests against real SwiftData containers.

### Task 2: Platform and UI
Files: FoodLog/FoodLogApp.swift, GeofenceService.swift, DiaryViews.swift, Editors.swift, DetectionView.swift, Info.plist; FoodLog.xcodeproj; FoodLogUITests/DiaryUITests.swift.
Consumes: Task 1 store. Produces: launchable app; manual diary and explicit simulation flow; region callbacks and notification routing.
- [x] Write UI tests for restaurant→visit→relaunch and simulation→confirm without permissions.
- [x] Create native project and views; use SDK declarations to verify platform calls.
- [x] Build simulator and unsigned device targets; run full XCTest suite and inspect simulator screenshot.

### Task 3: Review and handoff
Files: README.md, VALIDATION.md.
- [x] Review persistence, lifecycle and permissions independently; fix important findings and rerun affected checks.
- [x] Record actual verification, hardware limitations, and remaining P0 features. Physical device installation/field testing is separate from a successful device build.

## Progress

- Environment: Xcode 27.2 (27B52), iOS SDK/runtime 27.2. No FoodLog code or existing git repository. Paired iPhone 16 Pro visible; no signing team selected. No physical installation performed.
- New FoodLog folder isolates all work from sibling apps; no git/worktree needed for an empty new app.

- Task 1: complete for this scope; 15 store/policy tests pass, including real disk reopen and readonly-save rollback.
- Task 2: complete for this scope; 2 UI tests pass, simulator and unsigned Release device builds pass. Physical field validation remains open.
- Task 3: independent review completed; both reported issues reproduced RED then fixed GREEN; final suite 17/17. Detailed evidence and remaining QA in VALIDATION.md.
- No existing repository or branch was modified; no commits/push performed.
