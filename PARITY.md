# SPDX-License-Identifier: GPL-3.0-only
# QRAlarm iOS Port Parity Matrix

- **Upstream repository:** `sweakpl/qralarm-android`
- **Upstream commit:** `7433b464cb7bdf98c9ce6ea58740bcda0a110d59`
- **Upstream version:** `2.11.10` (versionCode `99`)
- **Upstream Kotlin LOC:** 25,265
- **Target license:** `GPL-3.0-only`

## Feature Parity Checklist

| Upstream Android Module / Feature | Upstream Kotlin Source | iOS Swift Counterpart |
|---|---|---|
| Domain alarm model, constants, repeating modes, snooze config, ringtone enum, volume mode | `core/domain/alarm/Alarm.kt`, `Constants.kt`, `Code.kt`, `AlarmRingingState.kt` | `Sources/QRAlarmCore/AlarmModels.swift`, `FoundationUtil.swift` |
| Next alarm occurrence calculator with DST safety | `core/domain/alarm/GetNextAlarmOccurrence.kt` | `Sources/QRAlarmCore/AlarmDomainUseCases.swift` |
| Set / Disable / Snooze / Dismiss / Advance / Start & Stop Ringing / Early Stopped / Reschedule / Skip / Next Alarm / Cancellation Lock / Copy / Delete / AddOrEdit / Migrate Ringtones | `core/domain/alarm/*.kt` | `Sources/QRAlarmCore/AlarmDomainUseCases.swift` |
| Delivery validator, ringing state, mute controller, volume controller, ringing session | `alarm/service/AlarmDeliveryValidator.kt`, `AlarmServiceRingingState.kt`, `session/*` | `Sources/QRAlarmCore/AlarmDomainUseCases.swift`, `RingtoneAudioEngine.swift`, `AlarmSchedulingCoordinator.swift` |
| Bundled ringtones, gentle wake-up volume ramp, vibration patterns, custom audio import | `core/ui/sound/AlarmRingtonePlayer.kt` | `Sources/QRAlarmCore/RingtoneAudioEngine.swift`, `AddEditAlarmSettingsViews.swift` |
| QR / barcode scanning (`ZXingCodeAnalyzer`, `ConsecutiveMatchCodeDetector`, `ScanOverlay`, `DisableAlarmScannerViewModel`, `CustomCodeScannerViewModel`) | `core/ui/components/code_scanner/*`, `features/disable_alarm_scanner/*`, `features/custom_code_scanner/*` | `Sources/QRAlarmCore/QRCodeEngine.swift`, `CodeScannerImageAnalyzer.swift`, `ScannerAndEmergencyViewModels.swift`, `Sources/QRAlarmApp/ScannerOverlayAndPicker.swift`, `AlarmRingingAndEmergencyViews.swift` |
| Default QR code image generation, export, share & print | `features/add_edit_alarm/util/DefaultCodeImageWriter.kt`, `DownloadCodeBottomSheet.kt` | `Sources/QRAlarmCore/QRCodeEngine.swift`, `Sources/QRAlarmApp/AddEditAlarmSettingsViews.swift` |
| Room SQLite database & DAOs (`alarm`, `code`, foreign key cleanup) | `core/storage/database/*`, `core/data/alarm/*` | `Sources/QRAlarmCore/SQLiteDatabase.swift` |
| DataStore preferences & `UserDataRepository` | `core/storage/datastore/*`, `core/data/user/UserDataRepositoryImpl.kt` | `Sources/QRAlarmCore/SQLiteDatabase.swift` |
| Backup & restore zip codec, DTOs, mappers | `core/domain/backup/*`, `core/data/backup/*` | `Sources/QRAlarmCore/BackupCodecAndMappers.swift`, `BackupAndSQLitePersistenceTests.swift` |
| `AlarmDraft`, `AlarmDraftMapper`, `AlarmScheduleCalculator` | `features/add_edit_alarm/model/AlarmDraft.kt`, `util/*` | `Sources/QRAlarmCore/ScheduleAndDraftMappers.swift` |
| `AlarmWrapper`, `AlarmWrapperMapper`, `HomeViewModel`, `AddEditAlarmFlowViewModel`, `AddEditAlarmViewModel`, `AdvancedAlarmSettingsViewModel`, `AlarmViewModel` | `features/home/*`, `features/add_edit_alarm/*`, `features/alarm/*` | `Sources/QRAlarmCore/HomeAndAlarmViewModels.swift` |
| `MainViewModel`, `OptimizationViewModel`, `EmergencySettingsViewModel`, `CodesManagementViewModel`, `BackupViewModel`, `ThemeViewModel`, `PermissionsViewModel` | `app/activity/MainViewModel.kt`, `features/*` | `Sources/QRAlarmCore/SettingsAndOnboardingViewModels.swift` |
| Emergency task slider challenge & global settings | `features/emergency/*` | `Sources/QRAlarmCore/ScannerAndEmergencyViewModels.swift`, `Sources/QRAlarmApp/AlarmRingingAndEmergencyViews.swift` |
| Home screen & alarm cards | `features/home/HomeScreen.kt`, `components/AlarmCard.kt` | `Sources/QRAlarmApp/HomeView.swift` |
| Add/Edit alarm screen, time/date pickers, repeat/snooze/ringtone/vibration/code sheets, advanced/special/chain settings | `features/add_edit_alarm/destinations/*` | `Sources/QRAlarmApp/AddEditAlarmViews.swift`, `AddEditAlarmSettingsViews.swift` |
| Alarm ringing screen | `features/alarm/AlarmScreen.kt` | `Sources/QRAlarmApp/AlarmRingingAndEmergencyViews.swift` |
| Menu, Codes Management, Theme, Backup, QRAlarm PRO, What's New dialog | `features/menu/*`, `features/codes_management/*`, `features/theme/*`, `features/backup/*`, `features/qralarm_pro/*`, `core/ui/components/WhatsNewDialog.kt` | `Sources/QRAlarmApp/MenuAndSettingsViews.swift` |
| Multi-page Onboarding & Optimization Guide | `features/onboarding/*`, `features/optimization/*` | `Sources/QRAlarmApp/OnboardingAndOptimizationViews.swift` |
| Design system colors, typography, spacing, components | `core/designsystem/*` | `Sources/QRAlarmApp/Theme.swift`, `QRAlarmDesignSystemComponents.swift` |
| Upcoming alarm widget snapshot & updater | `features/widget/*` | `Sources/QRAlarmCore/UpcomingAlarmWidgetEngine.swift` |
| Unit / Integration / UI tests | `app/src/test/java/com/sweak/qralarm/**` | `Tests/QRAlarmTests/*.swift`, `UITests/QRAlarmUITests/QRAlarmUITests.swift` |

## Platform Adaptations (Android -> iOS)

- **System Alarm Volume:** iOS does not allow modifying the system alarm stream volume directly; custom alarm volume is applied to the app's `AVAudioPlayer` output level and gentle wake-up progressively ramps `AVAudioPlayer.volume` from 8% to 100%.
- **Bundled Ringtones:** Synthesized deterministically as PCM WAV audio via `RingtoneAudioSynthesizer` so no proprietary audio binaries are required.
- **Notifications & Background Audio:** Uses `UNUserNotificationCenter` with `UNNotificationCategory` STOP/SNOOZE actions and `AVAudioSession` `.playback` category with `UIBackgroundModes: audio`.
- **Camera Scanner:** Uses `AVCaptureSession` + `AVCaptureMetadataOutput` on hardware devices and `SimulatedCodeScannerCamera` under Simulator and UI tests.
