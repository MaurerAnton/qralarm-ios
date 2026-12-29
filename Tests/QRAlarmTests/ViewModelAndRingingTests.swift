// SPDX-License-Identifier: GPL-3.0-only
import XCTest
import UIKit
import Combine
@testable import QRAlarmCore

final class ViewModelAndRingingTests: XCTestCase {

    // MARK: - RequiredPermissionsGate

    func testRequiredPermissionsGateBranches() {
        let scheduler = MockAlarmScheduler(canScheduleExactAlarmsFlag: true, canUseFullScreenIntentFlag: true)
        let gate = RequiredPermissionsGate(alarmScheduler: scheduler)

        // All granted -> proceed
        XCTAssertEqual(
            gate.evaluate(
                dialogState: PermissionsDialogState(),
                isCameraPermissionGranted: true,
                isNotificationsPermissionGranted: true,
                isCameraPermissionRequired: true
            ),
            .proceed
        )

        // Missing camera when required -> showDialog
        let missingCam = gate.evaluate(
            dialogState: PermissionsDialogState(),
            isCameraPermissionGranted: false,
            isNotificationsPermissionGranted: true,
            isCameraPermissionRequired: true
        )
        if case .showDialog(let state) = missingCam {
            XCTAssertTrue(state.isVisible)
            XCTAssertEqual(state.cameraPermissionState, false)
            XCTAssertNil(state.notificationsPermissionState)
        } else {
            XCTFail("Expected dialog")
        }

        // Missing camera when NOT required -> proceed
        XCTAssertEqual(
            gate.evaluate(
                dialogState: PermissionsDialogState(),
                isCameraPermissionGranted: false,
                isNotificationsPermissionGranted: true,
                isCameraPermissionRequired: false
            ),
            .proceed
        )

        // Re-evaluating existing dialog where all permissions now granted -> proceed
        let resolved = gate.evaluate(
            dialogState: PermissionsDialogState(isVisible: true, cameraPermissionState: false, notificationsPermissionState: false),
            isCameraPermissionGranted: true,
            isNotificationsPermissionGranted: true,
            isCameraPermissionRequired: true
        )
        XCTAssertEqual(resolved, .proceed)
    }

    // MARK: - AlarmWrapperMapper

    func testAlarmWrapperMapperSortingAndSkipSupport() {
        let repo = FakeAlarmsRepository()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 0))
        let mapper = AlarmWrapperMapper(
            canManipulateAlarm: CanManipulateAlarm(alarmsRepository: repo, clock: clock),
            clock: clock
        )

        let once = makeTestAlarm(alarmId: 1, hour: 9, minute: 0, isEnabled: true, repeatingMode: .once)
        let repeating = makeTestAlarm(alarmId: 2, hour: 6, minute: 0, isEnabled: true, repeatingMode: .days([.monday, .friday]))
        let skipped = makeTestAlarm(
            alarmId: 3,
            hour: 8,
            minute: 0,
            isEnabled: true,
            repeatingMode: .everyday,
            skipAlarmUntilTimeInMillis: clock.millis() + 5000
        )

        let wrappers = mapper.toAlarmWrappers(alarms: [once, repeating, skipped])
        XCTAssertEqual(wrappers.map(\.alarmId), [2, 3, 1])
        XCTAssertFalse(wrappers[0].skipNextAlarmConfig.isSkippingSupported) // once
        XCTAssertTrue(wrappers[1].skipNextAlarmConfig.isSkippingSupported)  // repeating
        XCTAssertTrue(wrappers[1].skipNextAlarmConfig.isSkippingNextAlarm)
    }

    // MARK: - HomeViewModel

    func testHomeViewModelToggleSkipCopyDeleteAndBackendEvents() throws {
        let repo = FakeAlarmsRepository()
        let codes = FakeCodesRepository()
        let userRepo = FakeUserDataRepository()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 6, minute: 0))
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let storage = FakeAlarmRingtoneStorage()
        let saveMarker = AlarmSaveMarker()

        let setAlarm = SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(alarmsRepository: repo, setAlarm: setAlarm, disableAlarm: disable)
        let snooze = SnoozeAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let reschedule = RescheduleAlarms(
            alarmsRepository: repo, alarmScheduler: scheduler, alarmNotifier: notifier,
            userDataRepository: userRepo, setAlarm: setAlarm, disableAlarm: disable,
            snoozeAlarm: snooze, advanceAlarmToNextOccurrence: advance, clock: clock
        )
        let canManip = CanManipulateAlarm(alarmsRepository: repo, clock: clock)
        let deleteUC = DeleteAlarm(alarmsRepository: repo, codesRepository: codes, alarmScheduler: scheduler, alarmRingtoneStorage: storage)
        let copyUC = CopyAlarm(alarmsRepository: repo, alarmRingtoneStorage: storage)
        let gate = RequiredPermissionsGate(alarmScheduler: scheduler)
        let mapper = AlarmWrapperMapper(canManipulateAlarm: canManip, clock: clock)

        let vm = HomeViewModel(
            alarmsRepository: repo,
            userDataRepository: userRepo,
            setAlarm: setAlarm,
            setNextAlarmSkipped: SetNextAlarmSkipped(alarmsRepository: repo, alarmScheduler: scheduler, rescheduleAlarms: reschedule),
            disableAlarm: disable,
            canManipulateAlarm: canManip,
            deleteAlarm: deleteUC,
            copyAlarm: copyUC,
            alarmSaveMarker: saveMarker,
            requiredPermissionsGate: gate,
            alarmWrapperMapper: mapper,
            clock: clock
        )

        var events: [HomeScreenBackendEvent] = []
        vm.onBackendEvent = { events.append($0) }

        // Add inactive alarm
        let id = try repo.addOrEditAlarm(makeTestAlarm(
            hour: 7, minute: 30, isEnabled: false, isUsingCode: false,
            nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30)
        ))

        XCTAssertEqual(vm.state.nonActiveAlarmWrappers.count, 1)

        // Enable via toggle
        vm.onEvent(.alarmEnabledChangeClicked(alarmId: id, enabled: true))
        XCTAssertEqual(repo.getAlarm(alarmId: id)?.isAlarmEnabled, true)
        XCTAssertEqual(vm.state.activeAlarmWrappers.count, 1)
        XCTAssertNotNil(vm.state.upcomingAlarmMessage)

        // Skip next on repeating alarm
        let repId = try repo.addOrEditAlarm(makeTestAlarm(
            hour: 8, minute: 0, isEnabled: true, repeatingMode: .days([.monday, .saturday]),
            nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 8, minute: 0)
        ))
        vm.onEvent(.skipNextAlarmChanged(alarmId: repId, skip: true))
        XCTAssertNotNil(repo.getAlarm(alarmId: repId)?.skipAlarmUntilTimeInMillis)

        // Copy alarm
        vm.onEvent(.copyAlarm(alarmId: id))
        XCTAssertEqual(repo.getAllAlarms().count, 3)

        // Try delete then confirm delete
        vm.onEvent(.tryDeleteAlarm(alarmId: id))
        XCTAssertTrue(vm.state.deleteAlarmDialogState.isVisible)
        vm.onEvent(.deleteAlarm(alarmId: id))
        XCTAssertNil(repo.getAlarm(alarmId: id))
        XCTAssertFalse(vm.state.deleteAlarmDialogState.isVisible)

        // Add alarm triggers navigation
        vm.onEvent(.addNewAlarm)
        XCTAssertTrue(events.contains(.redirectToAddEditAlarm(alarmId: nil)))

        // Missed alarm dialog clears user flag
        vm.onEvent(.alarmMissedDialogVisible(isVisible: true))
        XCTAssertFalse(userRepo.isAlarmMissedDetected)
        XCTAssertFalse(vm.state.isAlarmMissedDialogVisible)
    }

    // MARK: - AddEditAlarmFlow & AddEditAlarmViewModel

    func testAlarmDraftMapperAndAddEditFlowSave() throws {
        let repo = FakeAlarmsRepository()
        let codes = FakeCodesRepository()
        let userRepo = FakeUserDataRepository()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 0))
        let calc = AlarmScheduleCalculator(clock: clock)
        let mapper = AlarmDraftMapper(alarmScheduleCalculator: calc, clock: clock)
        let player = FakeAlarmRingtonePlayer()
        let previewController = RingtonePreviewController(alarmRingtonePlayer: player)
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let storage = FakeAlarmRingtoneStorage()
        let saveMarker = AlarmSaveMarker()

        let flow = AddEditAlarmFlowViewModel(
            idOfAlarmToEdit: 0,
            alarmRingtonePlayer: player,
            alarmsRepository: repo,
            codesRepository: codes,
            alarmDraftMapper: mapper
        )

        XCTAssertFalse(flow.isLoading)
        // New alarm defaults to now + 1 minute
        XCTAssertEqual(flow.draft.alarmHourOfDay, 7)
        XCTAssertEqual(flow.draft.alarmMinute, 1)

        let vm = AddEditAlarmViewModel(
            idOfAlarm: 0,
            alarmDraftHandle: flow,
            ringtonePreviewController: previewController,
            userDataRepository: userRepo,
            codesRepository: codes,
            alarmScheduler: scheduler,
            addOrEditAlarm: AddOrEditAlarm(alarmsRepository: repo, codesRepository: codes, alarmRingtoneStorage: storage),
            alarmSaveMarker: saveMarker,
            deleteAlarm: DeleteAlarm(alarmsRepository: repo, codesRepository: codes, alarmScheduler: scheduler, alarmRingtoneStorage: storage),
            setAlarm: SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock),
            alarmScheduleCalculator: calc,
            alarmDraftMapper: mapper,
            requiredPermissionsGate: RequiredPermissionsGate(alarmScheduler: scheduler),
            clock: clock
        )

        var events: [AddEditAlarmScreenBackendEvent] = []
        vm.onBackendEvent = { events.append($0) }

        // Modify draft settings
        vm.onEvent(.alarmTimeChanged(newAlarmHourOfDay: 6, newAlarmMinute: 45))
        vm.onEvent(.alarmRepeatingScheduleSelected(newAlarmRepeatingScheduleWrapper: AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .everyday)))
        vm.onEvent(.alarmSnoozeConfigurationSelected(newSnoozeNumberToDurationPair: AlarmDraft.SnoozePair(numberOfSnoozes: 2, durationInMinutes: 5)))
        vm.onEvent(.alarmRingtoneConfigSelected(newRingtone: .kalimba, newAlarmVolumePercentage: 80))
        vm.onEvent(.vibrationsEnabledChanged(areEnabled: true))
        vm.onEvent(.vibrationIntensitySelected(newVibrationIntensityPercentage: 60))
        vm.onEvent(.codeEnabledChanged(isEnabled: true))
        vm.onEvent(.alarmLabelChanged(newAlarmLabel: "Morning Run"))

        // Toggle preview
        vm.onEvent(.toggleAlarmRingtonePlayback(ringtone: .kalimba))
        XCTAssertEqual(previewController.playingRingtone, .kalimba)
        vm.onEvent(.toggleAlarmRingtonePlayback(ringtone: .kalimba))
        XCTAssertNil(previewController.playingRingtone)

        // Save alarm
        vm.onEvent(.trySaveAlarm(cameraPermissionStatus: true, notificationsPermissionStatus: true))
        XCTAssertTrue(events.contains(.alarmSaved))
        XCTAssertEqual(repo.getAllAlarms().count, 1)
        let saved = repo.getAllAlarms().first!
        XCTAssertEqual(saved.alarmHourOfDay, 6)
        XCTAssertEqual(saved.alarmMinute, 45)
        XCTAssertEqual(saved.repeatingMode, .days(DayOfWeek.allCases))
        XCTAssertEqual(saved.ringtone, .kalimba)
        XCTAssertEqual(saved.alarmVolumeMode, .custom(volumePercentage: 80))
        XCTAssertEqual(saved.vibrationIntensityPercentage, 60)
        XCTAssertEqual(saved.alarmLabel, "Morning Run")

        // Optimization guide state marked SHOULD_BE_SEEN on first save
        XCTAssertEqual(userRepo.optimizationGuideState, .shouldBeSeen)
    }

    // MARK: - AlarmViewModel

    func testAlarmViewModelStopSnoozeAndTemporaryMute() throws {
        let repo = FakeAlarmsRepository()
        let userRepo = FakeUserDataRepository()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 30))
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let muter = MockAlarmMuter()

        let setAlarm = SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(alarmsRepository: repo, setAlarm: setAlarm, disableAlarm: disable)
        let snooze = SnoozeAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let dismiss = DismissAlarm(alarmsRepository: repo, disableAlarm: disable, advanceAlarmToNextOccurrence: advance, userDataRepository: userRepo)

        let codeId = try repo.addOrEditAlarm(makeTestAlarm(
            hour: 7, minute: 30, isEnabled: true, isRunning: true,
            numberOfSnoozes: 2, numberOfSnoozesLeft: 2,
            isUsingCode: true, assignedCode: Code(codeId: 5, value: "qr-5", name: "Front Door"),
            alarmLabel: "Wake Up", temporaryMuteDurationInSeconds: 30
        ))

        let vm = AlarmViewModel(
            idOfAlarm: codeId,
            isTransient: false,
            alarmsRepository: repo,
            snoozeAlarm: snooze,
            dismissAlarm: dismiss,
            alarmMuter: muter,
            clock: clock
        )

        var events: [AlarmScreenBackendEvent] = []
        vm.onBackendEvent = { events.append($0) }

        XCTAssertEqual(vm.state.alarmLabel, "Wake Up")
        XCTAssertEqual(vm.state.codeName, "Front Door")
        XCTAssertTrue(vm.state.isSnoozeAvailable)
        XCTAssertTrue(vm.state.isEmergencyAvailable)

        // Stop with code enabled -> triggers temporary mute and requests scanner
        vm.onEvent(.tryStopAlarm(cameraPermissionStatus: true))
        XCTAssertTrue(muter.temporaryMuteCalls.contains(30))
        XCTAssertTrue(events.contains(.requestCodeScanToStopAlarm))

        // Snooze
        vm.onEvent(.snoozeAlarmClicked)
        XCTAssertTrue(events.contains(.snoozeAlarm))
        XCTAssertEqual(repo.getAlarm(alarmId: codeId)?.snoozeConfig.numberOfSnoozesLeft, 1)
        XCTAssertTrue(repo.getAlarm(alarmId: codeId)?.snoozeConfig.isAlarmSnoozed == true)
    }

    // MARK: - DisableAlarmScannerViewModel

    func testDisableAlarmScannerMatchesAndWarnsOnMismatch() throws {
        let repo = FakeAlarmsRepository()
        let userRepo = FakeUserDataRepository()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 30))
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let camera = SimulatedCodeScannerCamera()
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(
            alarmsRepository: repo,
            setAlarm: SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock),
            disableAlarm: disable
        )
        let dismiss = DismissAlarm(alarmsRepository: repo, disableAlarm: disable, advanceAlarmToNextOccurrence: advance, userDataRepository: userRepo)

        let id = try repo.addOrEditAlarm(makeTestAlarm(
            isEnabled: true,
            assignedCode: Code(codeId: 1, value: "EXPECTED-QR", name: "Kitchen"),
            isOpenCodeLinkEnabled: true
        ))

        let vm = DisableAlarmScannerViewModel(
            idOfAlarm: id,
            isDisablingBeforeAlarmFired: false,
            alarmsRepository: repo,
            dismissAlarm: dismiss,
            codeScannerCamera: camera
        )
        var events: [DisableAlarmScannerScreenBackendEvent] = []
        vm.onBackendEvent = { events.append($0) }
        vm.onEvent(.initializeCamera)

        // Wrong code does not dismiss
        vm.onEvent(.analyzeFrame(code: "WRONG-QR", hasStrongErrorCorrection: true))
        XCTAssertTrue(events.isEmpty)
        XCTAssertTrue(vm.state.shouldShowIncorrectCodeWarning)

        // Correct code dismisses and opens link when enabled
        vm.onEvent(.analyzeFrame(code: "EXPECTED-QR", hasStrongErrorCorrection: true))
        XCTAssertEqual(events.first, .correctCodeScanned(uriStringToOpen: "EXPECTED-QR"))
    }

    // MARK: - CustomCodeScannerViewModel Consecutive Match

    func testCustomCodeScannerStrongVsConsecutiveWeakFrames() {
        let userRepo = FakeUserDataRepository()
        let codesRepo = FakeCodesRepository()
        let camera = SimulatedCodeScannerCamera()
        let vm = CustomCodeScannerViewModel(
            shouldScanForDefaultCode: true,
            userDataRepository: userRepo,
            codesRepository: codesRepo,
            codeScannerCamera: camera
        )
        var savedCount = 0
        vm.onBackendEvent = { if $0 == .customCodeSaved { savedCount += 1 } }

        // Weak 1D barcode needs 3 consecutive matches
        vm.onEvent(.analyzeFrame(code: "1D-12345", hasStrongErrorCorrection: false))
        vm.onEvent(.analyzeFrame(code: "1D-12345", hasStrongErrorCorrection: false))
        XCTAssertEqual(savedCount, 0)
        vm.onEvent(.analyzeFrame(code: "1D-12345", hasStrongErrorCorrection: false))
        XCTAssertEqual(savedCount, 1)
        XCTAssertEqual(codesRepo.getDefaultAlarmCode()?.value, "1D-12345")
    }

    // MARK: - EmergencyViewModel

    func testEmergencyTaskCompletionAndRepeatingDisabled() {
        let repo = FakeAlarmsRepository()
        let userRepo = FakeUserDataRepository()
        let notifier = MockAlarmNotifier()
        let muter = MockAlarmMuter()
        let ringingState = AlarmServiceRingingState()
        ringingState.onRingingStarted()

        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 30))
        let scheduler = MockAlarmScheduler()
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(
            alarmsRepository: repo,
            setAlarm: SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock),
            disableAlarm: disable
        )
        let dismiss = DismissAlarm(alarmsRepository: repo, disableAlarm: disable, advanceAlarmToNextOccurrence: advance, userDataRepository: userRepo)

        userRepo.requiredMatches = 2
        userRepo.sliderRange = 0...10
        userRepo.disableRepeating = true

        let id = try! repo.addOrEditAlarm(makeTestAlarm(isEnabled: true, repeatingMode: .everyday))

        var toggle = false
        let vm = EmergencyViewModel(
            idOfAlarmToCancel: id,
            dismissAlarm: dismiss,
            alarmRingingState: ringingState,
            userDataRepository: userRepo,
            alarmNotifier: notifier,
            alarmMuter: muter,
            randomGenerator: { range in
                toggle.toggle()
                return toggle ? range.lowerBound : range.upperBound
            },
            completionDelay: 0
        )

        XCTAssertEqual(vm.state.emergencyTaskConfig.remainingMatches, 2)
        vm.onEvent(.onTaskStarted)
        XCTAssertTrue(vm.state.isTaskStarted)

        // First match -> remaining becomes 1 and alarm is muted for emergency task
        vm.onEvent(.onTaskValueChanged(value: vm.state.emergencyTaskConfig.targetValue))
        vm.onEvent(.onTaskValueSelected)
        XCTAssertEqual(vm.state.emergencyTaskConfig.remainingMatches, 1)
        XCTAssertEqual(muter.emergencyTaskMuteCalls, 1)

        // Second match -> completed
        vm.onEvent(.onTaskValueChanged(value: vm.state.emergencyTaskConfig.targetValue))
        vm.onEvent(.onTaskValueSelected)
        XCTAssertTrue(vm.state.emergencyTaskConfig.isCompleted)
        XCTAssertEqual(vm.state.emergencyTaskConfig.remainingMatches, 0)
        XCTAssertEqual(notifier.emergencyDisabledNotificationsCount, 1)
        XCTAssertEqual(vm.backendEventsBox.value, .emergencyTaskCompleted)
    }

    // MARK: - RingingSession, Mute Controller & Volume Controller

    func testRingingSessionStartsAudioVibrationAndStopsCleanly() {
        let player = FakeAlarmRingtonePlayer()
        let muteController = AlarmMuteController()
        let volumeController = AlarmVolumeController()
        let session = RingingSession.Factory(
            playerFactory: { player },
            alarmMuteController: muteController,
            alarmVolumeController: volumeController
        ).create(alarm: makeTestAlarm(
            ringtone: .gentleGuitar,
            vibrationIntensityPercentage: 75,
            gentleWakeUpDurationInSeconds: 30
        ))

        session.start()
        XCTAssertEqual(player.playedRingtones.count, 1)
        XCTAssertEqual(player.playedRingtones.first?.0, .gentleGuitar)
        XCTAssertEqual(player.playedRingtones.first?.1, 30)
        XCTAssertEqual(player.vibrationStarted.count, 1)
        XCTAssertEqual(player.vibrationStarted.first?.0, 75)
        XCTAssertEqual(player.vibrationStarted.first?.1, 30)

        // Temporary mute honored once per session
        muteController.muteTemporarily(durationInSeconds: 10)
        muteController.muteTemporarily(durationInSeconds: 10)
        XCTAssertGreaterThanOrEqual(player.stopCount, 1)
        muteController.clearScheduledResume()

        session.stop()
        XCTAssertEqual(player.destroyCount, 1)
        // Idempotent stop
        session.stop()
        XCTAssertEqual(player.destroyCount, 1)
    }

    func testAlarmVolumeControllerCustomLevelCalculation() {
        XCTAssertEqual(AlarmVolumeController.customVolumeLevel(minVolume: 0, maxVolume: 7, volumePercentage: 100), 7)
        XCTAssertEqual(AlarmVolumeController.customVolumeLevel(minVolume: 0, maxVolume: 7, volumePercentage: 50), 3)
        XCTAssertEqual(AlarmVolumeController.customVolumeLevel(minVolume: 2, maxVolume: 10, volumePercentage: 0), 3)
    }

    // MARK: - QRCodeGenerator & Ringtone Synthesizer

    func testQRCodeGenerationPNGExportAndVisionRoundTrip() throws {
        let generator = QRCodeGenerator()
        let payload = "QRAlarm-Default-Code"
        let image = try generator.generateQRCode(from: payload, size: CGSize(width: 256, height: 256))
        XCTAssertGreaterThan(image.size.width, 256)
        XCTAssertNotNil(image.pngData())
        XCTAssertTrue(generator.roundTripVerify(value: payload))

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("qralarm_qr_test_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let savedUri = try generator.saveDefaultQRCode(value: payload, directory: dir)
        XCTAssertTrue(savedUri.hasPrefix("file://"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: URL(string: savedUri)!.path))
    }

    func testRingtoneAudioSynthesizerProducesValidWAVForAllRingtones() {
        for ringtone in Alarm.Ringtone.allCases {
            let data = RingtoneAudioSynthesizer.synthesizeWAVData(for: ringtone, sampleRate: 8000, durationSeconds: 0.5)
            XCTAssertGreaterThan(data.count, 44, "Expected non-empty WAV for \(ringtone)")
            XCTAssertEqual(String(data: data.prefix(4), encoding: .ascii), "RIFF")
            XCTAssertEqual(String(data: data.subdata(in: 8..<12), encoding: .ascii), "WAVE")
        }
    }

    // MARK: - Widget Updater, Scheduling Coordinator & Settings VMs

    func testWidgetUpdaterSnapshot() throws {
        let repo = FakeAlarmsRepository()
        let now = TestTime.date(year: 2026, month: 10, day: 17, hour: 6, minute: 0)
        let clock = FixedClock(date: now)
        let todayAlarmMillis = TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 45)
        _ = try repo.addOrEditAlarm(makeTestAlarm(
            hour: 7, minute: 45, isEnabled: true,
            nextAlarmTimeInMillis: todayAlarmMillis,
            alarmLabel: "Work"
        ))

        let updater = QRAlarmWidgetUpdater(
            getNextAlarm: GetNextAlarm(alarmsRepository: repo),
            clock: clock
        )

        XCTAssertEqual(updater.snapshotBox.value.timeText, "07:45")
        XCTAssertEqual(updater.snapshotBox.value.dayBadgeText, "Today")
        XCTAssertEqual(updater.snapshotBox.value.labelText, "Work")
        XCTAssertEqual(updater.snapshotBox.value.slot, .nextAlarm)
    }

    func testCodesManagementBackupAndThemeViewModels() throws {
        let userRepo = FakeUserDataRepository()
        let codesRepo = FakeCodesRepository()
        codesRepo.seedCode(Code(codeId: 1, value: "qr-1", name: "Kitchen"))
        codesRepo.seedCode(Code(codeId: 2, value: "qr-2", name: "Hall"))
        codesRepo.defaultCodeId = 1

        let codesVM = CodesManagementViewModel(codesRepository: codesRepo)
        XCTAssertEqual(codesVM.state.defaultAlarmCode?.codeId, 1)
        XCTAssertEqual(codesVM.state.otherCodes.map(\.codeId), [2])

        codesVM.onEvent(.pickExistingCodeAsDefaultClicked)
        XCTAssertTrue(codesVM.state.isPickingDefault)
        codesVM.onEvent(.codePickedAsDefault(code: codesRepo.getCode(codeId: 2)!))
        XCTAssertEqual(codesVM.state.defaultAlarmCode?.codeId, 2)

        codesVM.onEvent(.clearDefaultCodeClicked)
        XCTAssertNil(codesVM.state.defaultAlarmCode)

        let themeVM = ThemeViewModel(userDataRepository: userRepo)
        var proRedirected = false
        themeVM.onBackendEvent = { if $0 == .redirectToQRAlarmPro { proRedirected = true } }
        themeVM.onEvent(.onDynamicThemeToggled(isChecked: true))
        XCTAssertEqual(userRepo.theme, .dynamic)
        themeVM.onEvent(.onCustomThemeToggled)
        XCTAssertTrue(proRedirected)

        // Permissions onboarding VM
        let scheduler = MockAlarmScheduler()
        let permVM = PermissionsViewModel(
            alarmScheduler: scheduler,
            userDataRepository: userRepo,
            checkBackgroundWorkPermission: { true }
        )
        XCTAssertTrue(permVM.state.permissionsRequiringInteraction.contains(.camera))
        permVM.onEvent(.permissionsUpdated(cameraPermissionGranted: true, notificationsPermissionGranted: true))
        XCTAssertTrue(permVM.state.permissionsRequiringInteraction.isEmpty)
        permVM.onEvent(.cameraPermissionClicked)
        XCTAssertTrue(permVM.state.areAllRequiredPermissionsHandled)
        permVM.onEvent(.letsGoClicked)
        XCTAssertTrue(userRepo.isIntroductionFinished)
    }
}
