# FocusFlow ✨

A clean, interactive focus-session and productivity app built with **Flutter + Dart**.

## Features
- Pomodoro-style focus timer with 15, 25, 45, and 60-minute sessions
- Start, pause, and reset controls with a live circular progress indicator
- Add, complete, and delete tasks
- Daily focus-time total saved locally on the device
- Responsive layout for narrow and wide screens
- GitHub Actions workflow for Flutter analysis and tests

## Getting started

1. Install the [Flutter SDK](https://docs.flutter.dev/get-started/install) and set up an emulator, browser, or connected device.
2. Clone this repository.
3. Run:

```bash
flutter pub get
flutter run
```

## Checks

```bash
flutter analyze
flutter test
```

## Tech stack
- Flutter Material 3
- Dart
- `shared_preferences` for local focus-time persistence

## Notes
Task items and the current timer are session-only in this starter version. Focus-time totals persist locally on the device.
