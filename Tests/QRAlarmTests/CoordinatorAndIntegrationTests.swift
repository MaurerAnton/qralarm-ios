// SPDX-License-Identifier: GPL-3.0-only
import XCTest
import Foundation
import UserNotifications
@testable import QRAlarmCore

final class CoordinatorAndIntegrationTests: XCTestCase {

    func testAlarmSchedulingCoordinatorLifecycleAndDelivery() throws {
        let container = AppContainer.makeInMemory(
            clock: FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 30))
        )
        let clock = container.clock as! FixedClock
        let coordinator = AlarmSchedulingCoordinator(
            alarmsRepository: container.alarmsRepository,
            alarmScheduler: container.alarmScheduler,
            alarmRingingState: container.alarmRingingState,
            startAlarmRinging: container.startAlarmRinging,
            stopAlarmRinging: container.stopAlarmRinging,
            handleEarlyStoppedAlarm: container.handleEarlyStoppedAlarm,
            snoozeAlarm: container.snoozeAlarm,
            dismissAlarm: container.dismissAlarm,
            rescheduleAlarms: container.rescheduleAlarms,
            deliveryValidator: container.deliveryValidator,
            clock: clock
        )

        let alarmId = try container.alarmsRepository.addOrEditAlarm(makeTestAlarm(
            hour: 7,
            minute: 30,
            isEnabled: true,
            repeatingMode: .days([.monday, .saturday]),
            nextAlarmTimeInMillis: clock.millis()
        ))

        let route = coordinator.handleAlarmDelivery(alarmId: alarmId, isSnoozeAlarm: false)
        XCTAssertEqual(route, .presentRinging(alarmId: alarmId, isSnoozeAlarm: false))
        XCTAssertTrue(container.alarmRingingState.isAnyAlarmRinging)
        XCTAssertEqual(coordinator.activeAlarmId, alarmId)

        // Snooze
        coordinator.handleSnooze(alarmId: alarmId)
        XCTAssertFalse(container.alarmRingingState.isAnyAlarmRinging)
        XCTAssertEqual(container.alarmsRepository.getAlarm(alarmId: alarmId)?.snoozeConfig.isAlarmSnoozed, true)

        // Dismiss with code scanned
        let dismissRoute = coordinator.handleDismiss(alarmId: alarmId, reason: .codeScanned)
        if case .completedDismiss(let id) = dismissRoute {
            XCTAssertEqual(id, alarmId)
        } else {
            XCTFail("Expected completedDismiss")
        }
        XCTAssertEqual(container.alarmsRepository.getAlarm(alarmId: alarmId)?.snoozeConfig.isAlarmSnoozed, false)
    }

    func testNotificationPayloadParsingAndFormatter() {
        let openInfo: [AnyHashable: Any] = ["alarmId": Int64(12), "isSnoozeAlarm": true]
        let parsedOpen = AlarmNotificationPayloadParser.parse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: openInfo
        )
        XCTAssertEqual(parsedOpen, .openAlarm(alarmId: 12, isSnoozeAlarm: true))

        let stopInfo: [AnyHashable: Any] = ["alarmId": 12, "isSnoozeAlarm": false]
        let parsedStop = AlarmNotificationPayloadParser.parse(
            actionIdentifier: AlarmNotificationPayloadParser.stopActionIdentifier,
            userInfo: stopInfo
        )
        XCTAssertEqual(parsedStop, .stopAlarm(alarmId: 12, isSnoozeAlarm: false))

        let snoozeInfo: [AnyHashable: Any] = ["alarmId": NSNumber(value: 15)]
        let parsedSnooze = AlarmNotificationPayloadParser.parse(
            actionIdentifier: AlarmNotificationPayloadParser.snoozeActionIdentifier,
            userInfo: snoozeInfo
        )
        XCTAssertEqual(parsedSnooze, .snoozeAlarm(alarmId: 15))

        let parsedUnknown = AlarmNotificationPayloadParser.parse(actionIdentifier: "x", userInfo: [:])
        XCTAssertEqual(parsedUnknown, .unknown)

        let alarm = makeTestAlarm(alarmId: 9, hour: 7, minute: 15, alarmLabel: "Standup")
        let firing = AlarmNotificationFormatter.firingNotification(alarm: alarm, isSnoozeAlarm: false)
        XCTAssertEqual(firing.identifier, "qralarm.alarm.9")
        XCTAssertTrue(firing.title.contains("Standup"))
        XCTAssertTrue(firing.body.contains("07:15"))

        let upcoming = AlarmNotificationFormatter.upcomingNotification(alarm: alarm, isSnoozeAlarm: true)
        XCTAssertEqual(upcoming.identifier, "qralarm.upcoming.9")
        XCTAssertTrue(upcoming.body.contains("snoozed until 07:15"))
    }

    func testUNAlarmSchedulerTracksState() {
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 6, minute: 0))
        let scheduler = UNAlarmScheduler(clock: clock)

        let target = clock.millis() + 60_000
        scheduler.setAlarm(alarmId: 3, alarmTimeInMillis: target, isSnoozeAlarm: true)
        let entry = scheduler.scheduledAlarmEntry(for: 3)
        XCTAssertEqual(entry?.timeInMillis, target)
        XCTAssertEqual(entry?.isSnooze, true)

        scheduler.cancelAlarm(alarmId: 3)
        XCTAssertNil(scheduler.scheduledAlarmEntry(for: 3))

        XCTAssertTrue(scheduler.canScheduleExactAlarms())
        scheduler.setExactAlarmsAllowed(false)
        XCTAssertFalse(scheduler.canScheduleExactAlarms())
    }

    func testMainViewModelStartupMigratesLegacyCodeAndDismissesWhatsNew() {
        let container = AppContainer.makeInMemory()
        // Set legacy default alarm code in preferences before MainViewModel startup
        let userRepo = container.userDataRepository
        userRepo.setIntroductionFinished(finished: true)
        userRepo.setWhatsNewLastShownVersionCode(versionCode: nil)
        userRepo.setEmergencyRequiredMatches(matches: 999) // invalid value to trigger reset

        let mainVM = MainViewModel(
            userDataRepository: userRepo,
            alarmsRepository: container.alarmsRepository,
            alarmRingingState: container.alarmRingingState,
            codesRepository: container.codesRepository,
            rescheduleAlarms: container.rescheduleAlarms,
            shouldShowWhatsNew: container.shouldShowWhatsNew,
            resetUnavailableEmergencyRequiredMatches: container.resetUnavailableEmergencyRequiredMatches,
            migrateCustomRingtonesToDeviceProtectedStorage: container.migrateCustomRingtones
        )

        XCTAssertFalse(mainVM.state.shouldShowSplashScreen)
        XCTAssertTrue(mainVM.state.isIntroductionFinished)
        XCTAssertTrue(mainVM.state.isWhatsNewDialogVisible)
        XCTAssertEqual(userRepo.emergencyRequiredMatches, 50)

        mainVM.onEvent(.onWhatsNewDialogDismissed)
        XCTAssertFalse(mainVM.state.isWhatsNewDialogVisible)
        XCTAssertEqual(userRepo.whatsNewLastShownVersionCode, 99)
    }

    func testEmergencySettingsAndOptimizationViewModels() {
        let userRepo = FakeUserDataRepository()
        let vm = EmergencySettingsViewModel(userDataRepository: userRepo)
        XCTAssertEqual(vm.state.selectedSliderRangeIndex, 2)
        XCTAssertEqual(vm.state.selectedRequiredMatchesIndex, 2)

        vm.onEvent(.sliderRangeSelected(index: 0))
        XCTAssertEqual(userRepo.emergencySliderRange, 0...50)

        vm.onEvent(.requiredMatchesSelected(index: 4))
        XCTAssertEqual(userRepo.emergencyRequiredMatches, 100)

        vm.onEvent(.disableRepeatingAlarmsEnabledChanged(isEnabled: false))
        XCTAssertFalse(userRepo.isEmergencyDisableRepeatingAlarmsEnabled)

        userRepo.optimizationGuideState = .shouldBeSeen
        let optVM = OptimizationViewModel(
            isLaunchedFromMenu: false,
            userDataRepository: userRepo,
            checkBatteryOptimization: { false }
        )
        XCTAssertTrue(optVM.state.shouldDelayInstructionsTransitions)
        XCTAssertFalse(optVM.state.isIgnoringBatteryOptimizations)
        XCTAssertEqual(userRepo.optimizationGuideState, .hasBeenSeen)
    }

    func testAdvancedAlarmSettingsViewModelMutations() {
        let repo = FakeAlarmsRepository()
        let codes = FakeCodesRepository()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 0))
        let calc = AlarmScheduleCalculator(clock: clock)
        let mapper = AlarmDraftMapper(alarmScheduleCalculator: calc, clock: clock)
        let flow = AddEditAlarmFlowViewModel(
            idOfAlarmToEdit: 0,
            alarmRingtonePlayer: FakeAlarmRingtonePlayer(),
            alarmsRepository: repo,
            codesRepository: codes,
            alarmDraftMapper: mapper
        )
        let advVM = AdvancedAlarmSettingsViewModel(alarmDraftHandle: flow)

        advVM.onEvent(.gentleWakeUpDurationSelected(newGentleWakeUpDurationInSeconds: 60))
        XCTAssertEqual(flow.draft.gentleWakeupDurationInSeconds, 60)

        advVM.onEvent(.temporaryMuteDurationSelected(newTemporaryMuteDurationInSeconds: 45))
        XCTAssertEqual(flow.draft.temporaryMuteDurationInSeconds, 45)

        advVM.onEvent(.cancelLockDurationSelected(newCancelLockDurationInMinutes: 180))
        XCTAssertEqual(flow.draft.cancelLockDurationInMinutes, 180)

        advVM.onEvent(.openCodeLinkEnabledChanged(isEnabled: true))
        XCTAssertTrue(flow.draft.isOpenCodeLinkEnabled)

        advVM.onEvent(.emergencyTaskEnabledChanged(isEnabled: false))
        XCTAssertFalse(flow.draft.isEmergencyTaskEnabled)
    }
}
