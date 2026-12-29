# SPDX-License-Identifier: GPL-3.0-only
# QRAlarm for iOS

Native Swift and SwiftUI iOS port of **QRAlarm - QR Code Alarm Clock** ([sweakpl/qralarm-android](https://github.com/sweakpl/qralarm-android), commit `7433b464cb7bdf98c9ce6ea58740bcda0a110d59`, version 2.11.10).

QRAlarm gets you out of bed by requiring you to scan a QR code or barcode placed away from your bed to disable a ringing alarm.

## Features

- **Alarm Scheduling & Next-Occurrence Engine:** One-shot, repeating weekdays, weekend, everyday, and custom days with DST-safe wall-clock calculations, skip-next-alarm support, and local notification scheduling via `UserNotifications`.
- **QR / Barcode Scanning to Dismiss:** Live camera scanning using `AVCaptureSession` + `AVCaptureMetadataOutput`, static image decoding via `Vision`, and photo-library QR decoding. Includes a deterministic simulated scanner camera for Simulator and XCUITest runs.
- **Full-Screen Ringing Experience:** `AVAudioPlayer` alarm playback with gentle wake-up volume ramp, synthesized built-in ringtones (`Gentle guitar`, `Kalimba`, `Classic alarm`, `Alarm clock`, `Rooster`, `Air horn`, `System default`, `Custom sound`), custom audio file import, vibration patterns, snooze count/duration, temporary mute, and emergency fallback task.
- **Default QR Code Generator:** Generates high-contrast QR codes via `CoreImage` (`CIQRCodeGenerator`) with PNG export, sharing, and printing.
- **Codes Management & Backup/Restore:** Manage default and saved codes, rename codes, and export/import complete `.qralarmbackup` zip archives containing alarms, codes, ringtones, and preferences.
- **Persistence:** Embedded SQLite (`libsqlite3`) storage with full CRUD, foreign-key cleanup, and preference persistence.
- **Onboarding & Optimization Guide:** 5-page onboarding with permission requests, optimization steps, What's New dialog, theme selection, and QRAlarm PRO overview.

## Architecture

- `Sources/QRAlarmCore`: Static library containing all models, domain use cases, SQLite database & repositories, backup codec, alarm scheduling & ringing engine (`AVFoundation`), QR/barcode generator & analyzer (`CoreImage`/`Vision`), notifications bridge (`UserNotifications`), and ViewModels.
- `Sources/QRAlarmApp`: SwiftUI application shell, navigation, screens, sheets, dialogs, and design system.
- `Tests/QRAlarmTests`: Unit and integration test suite linking `QRAlarmCore`.
- `UITests/QRAlarmUITests`: End-to-end XCUITest UI suite covering onboarding, creating/editing/toggling/copying/skipping/deleting alarms, menu/settings/backup/codes/emergency/theme, and ringing snooze/scan flows.

## Building & Testing

Requires Xcode 16+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
xcodegen generate
xcodebuild test -project QRAlarm.xcodeproj -scheme QRAlarm -destination 'platform=iOS Simulator,name=iPhone 16'
```

## License

Licensed under the GNU General Public License v3.0 only (`GPL-3.0-only`). See [LICENSE](LICENSE) and [NOTICE](NOTICE).
