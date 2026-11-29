# Changelog

All notable changes are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [0.1.0] - 2026-11-28

### Added

- `Navigator` with queued `push`, `pop`, `popToRoot`, `pop(to:)`, `setStack`, `present`, `dismiss`, `dismissModal`, `dismissAll` and `open`, and observable `routes` and `depth`.
- `RouteRegistry` with `include(_:)` for feature modules.
- `NavigationRoot` with `decorateScreens`, `onOpenURL` and universal link handling.
- `.popGuard` for the back button, swipe-back and programmatic pops.
- Sheets (detents, grabber, `isDismissDisabled`, `onDismissAttempt`) and full-screen covers, both with `onDismiss`.
- `DeepLinkRouter` with URL patterns and the `.replaceStack` and `.append` strategies.
- `NavigationTransition` with a built-in `.fade`.
- `NavigationEvent` and `Navigator.eventHandler`.
- Example app and UI tests.
- GitHub Actions CI running the package scheme and the Example app scheme (hosted unit tests and UI tests).
- UI tests for sheet swipe-dismiss with `onDismiss`, dismiss-disabled sheets with `onDismissAttempt`, cross-dissolve and flip covers, and environment set above `NavigationRoot`.
- Documentation: README, diagrams, `docs/ARCHITECTURE.md`, `CONTRIBUTING.md` and `SECURITY.md`.

### Changed

- Rewritten on `UINavigationController`; `NavigationStack` is no longer used.
- `ROADMAP.md` moved to `docs/ROADMAP.md`.
- A pop guard runs at most once per screen per attempt.
- Documentation: environment set above `NavigationRoot` reaches screens (UI-tested); `decorateScreens` is optional for environment injection.

### Fixed

- Full-width swipe-back (iOS 26+) now consults pop guards and skips custom animators (no UI test yet).

### Removed

- The non-functional `TabDestination` stub.

[Unreleased]: https://github.com/RafaSG13/NavigatorUI/compare/0.1.0...HEAD
[0.1.0]: https://github.com/RafaSG13/NavigatorUI/releases/tag/0.1.0
