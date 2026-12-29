// SPDX-License-Identifier: GPL-3.0-only
import XCTest
import Foundation
@testable import QRAlarmCore

final class AlarmDomainUseCasesTests: XCTestCase {

    // MARK: - GetNextAlarmOccurrence (including DST tests from upstream)

    func testOneTimeAlarmDatedBeforeSpringForwardKeepsWallClockTime() {
        let cal = TestTime.makeCalendar(TestTime.berlin)
        // Spring forward in Europe/Berlin: 2026-03-29 02:00 -> 03:00
        let now = TestTime.date(year: 2026, month: 3, day: 29, hour: 10, minute: 0, timeZone: TestTime.berlin)
        let persistedDate = TestTime.date(year: 2026, month: 3, day: 27, hour: 2, minute: 30, timeZone: TestTime.berlin)

        let result = GetNextAlarmOccurrence.invoke(
            hourOfDay: 2,
            minute: 30,
            repeatingMode: .once,
            onlyOnceAlarmDateInMillis: persistedDate.epochMillis,
            skipUntilTimeInMillis: nil,
            now: now,
            calendar: cal
        )

        // Next calendar day after spring-forward night at 02:30 wall clock
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: result)
        XCTAssertEqual(comps.year, 2026)
        XCTAssertEqual(comps.month, 3)
        XCTAssertEqual(comps.day, 30)
        XCTAssertEqual(comps.hour, 2)
        XCTAssertEqual(comps.minute, 30)
    }

    func testRepeatingAlarmAcrossSpringForwardGapKeepsWallClockTime() {
        let cal = TestTime.makeCalendar(TestTime.berlin)
        let now = TestTime.date(year: 2026, month: 3, day: 28, hour: 10, minute: 0, timeZone: TestTime.berlin)

        let result = GetNextAlarmOccurrence.invoke(
            hourOfDay: 2,
            minute: 30,
            repeatingMode: .days([.monday]),
            onlyOnceAlarmDateInMillis: 0,
            skipUntilTimeInMillis: nil,
            now: now,
            calendar: cal
        )

        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: result)
        XCTAssertEqual(comps.day, 30)
        XCTAssertEqual(comps.hour, 2)
        XCTAssertEqual(comps.minute, 30)
    }

    func testRepeatingAlarmRepeatedHourAfterFallBackIsToday() {
        let cal = TestTime.makeCalendar(TestTime.berlin)
        // Fall back: 2026-10-25 03:00 -> 02:00. 02:15 before fallback (CEST +2) vs 02:30 CEST
        let now = TestTime.date(year: 2026, month: 10, day: 25, hour: 2, minute: 15, timeZone: TestTime.berlin)

        let result = GetNextAlarmOccurrence.invoke(
            hourOfDay: 2,
            minute: 30,
            repeatingMode: .days([.sunday]),
            onlyOnceAlarmDateInMillis: 0,
            skipUntilTimeInMillis: nil,
            now: now,
            calendar: cal
        )

        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: result)
        XCTAssertEqual(comps.day, 25)
        XCTAssertEqual(comps.hour, 2)
        XCTAssertEqual(comps.minute, 30)
    }

    func testNextOccurrenceSkipsUntilTime() {
        let cal = TestTime.makeCalendar(TestTime.utc)
        let now = TestTime.date(year: 2026, month: 10, day: 17, hour: 6, minute: 0)
        let skipUntil = TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30)

        let result = GetNextAlarmOccurrence.invoke(
            hourOfDay: 7,
            minute: 30,
            repeatingMode: .days([.saturday, .sunday]),
            onlyOnceAlarmDateInMillis: 0,
            skipUntilTimeInMillis: skipUntil,
            now: now,
            calendar: cal
        )

        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: result)
        XCTAssertEqual(comps.day, 18) // Sunday
        XCTAssertEqual(comps.hour, 7)
        XCTAssertEqual(comps.minute, 30)
    }

    // MARK: - AddOrEditAlarm

    func testAddOrEditAlarmCreatesNewCodeAndCleanup() throws {
        let alarmsRepo = FakeAlarmsRepository()
        let codesRepo = FakeCodesRepository()
        let ringtoneStorage = FakeAlarmRingtoneStorage()
        let useCase = AddOrEditAlarm(
            alarmsRepository: alarmsRepo,
            codesRepository: codesRepo,
            alarmRingtoneStorage: ringtoneStorage
        )

        let newCode = Code(codeId: 0, value: "kitchen-qr", name: nil)
        let result = try useCase.invoke(alarm: makeTestAlarm(assignedCode: newCode))

        XCTAssertEqual(result.alarmId, 1)
        let stored = alarmsRepo.getAlarm(alarmId: result.alarmId)
        XCTAssertEqual(stored?.assignedCode?.value, "kitchen-qr")
        XCTAssertEqual(stored?.assignedCode?.codeId, 1)
        XCTAssertEqual(codesRepo.cleanupCount, 1)
    }

    func testAddOrEditAlarmRenamesExistingCodeIfChanged() throws {
        let alarmsRepo = FakeAlarmsRepository()
        let codesRepo = FakeCodesRepository()
        codesRepo.seedCode(Code(codeId: 7, value: "kitchen-qr", name: "Kitchen"))
        let useCase = AddOrEditAlarm(
            alarmsRepository: alarmsRepo,
            codesRepository: codesRepo,
            alarmRingtoneStorage: FakeAlarmRingtoneStorage()
        )

        let renamed = Code(codeId: 7, value: "kitchen-qr", name: "Fridge")
        _ = try useCase.invoke(alarm: makeTestAlarm(assignedCode: renamed))

        XCTAssertEqual(codesRepo.updateCodeNameCalls.count, 1)
        XCTAssertEqual(codesRepo.updateCodeNameCalls.first?.0, 7)
        XCTAssertEqual(codesRepo.updateCodeNameCalls.first?.1, "Fridge")
    }

    func testAddOrEditAlarmDoesNotRenameUnchangedCode() throws {
        let codesRepo = FakeCodesRepository()
        codesRepo.seedCode(Code(codeId: 7, value: "kitchen-qr", name: "Kitchen"))
        let useCase = AddOrEditAlarm(
            alarmsRepository: FakeAlarmsRepository(),
            codesRepository: codesRepo,
            alarmRingtoneStorage: FakeAlarmRingtoneStorage()
        )

        _ = try useCase.invoke(alarm: makeTestAlarm(assignedCode: Code(codeId: 7, value: "kitchen-qr", name: "Kitchen")))
        XCTAssertEqual(codesRepo.updateCodeNameCalls.count, 0)
    }

    func testAddOrEditAlarmSavesCustomRingtone() throws {
        let alarmsRepo = FakeAlarmsRepository()
        let storage = FakeAlarmRingtoneStorage()
        let useCase = AddOrEditAlarm(
            alarmsRepository: alarmsRepo,
            codesRepository: FakeCodesRepository(),
            alarmRingtoneStorage: storage
        )

        let result = try useCase.invoke(
            alarm: makeTestAlarm(customRingtoneUriString: nil),
            temporaryCustomRingtoneContentUriString: "picked-ringtone-uri"
        )

        XCTAssertEqual(result, .success(alarmId: result.alarmId))
        XCTAssertEqual(alarmsRepo.getAlarm(alarmId: result.alarmId)?.customRingtoneUriString, "file:///ringtones/\(result.alarmId)")
    }

    func testAddOrEditAlarmReportsCustomRingtoneFailureButKeepsAlarm() throws {
        let alarmsRepo = FakeAlarmsRepository()
        let storage = FakeAlarmRingtoneStorage()
        storage.saveThrowError = NSError(domain: "test", code: 1)
        let useCase = AddOrEditAlarm(
            alarmsRepository: alarmsRepo,
            codesRepository: FakeCodesRepository(),
            alarmRingtoneStorage: storage
        )

        let result = try useCase.invoke(
            alarm: makeTestAlarm(customRingtoneUriString: nil),
            temporaryCustomRingtoneContentUriString: "bad-uri"
        )

        if case .customRingtoneSaveFailed(let alarmId) = result {
            XCTAssertNotNil(alarmsRepo.getAlarm(alarmId: alarmId))
            XCTAssertNil(alarmsRepo.getAlarm(alarmId: alarmId)?.customRingtoneUriString)
        } else {
            XCTFail("Expected customRingtoneSaveFailed")
        }
    }

    // MARK: - AdvanceAlarmToNextOccurrence

    func testAdvanceOnceAlarmDisablesAndCancels() {
        let repo = FakeAlarmsRepository()
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 31))
        let alarmId = try! repo.addOrEditAlarm(makeTestAlarm(
            isEnabled: true,
            repeatingMode: .once,
            nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30)
        ))

        let setAlarm = SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let disableAlarm = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(alarmsRepository: repo, setAlarm: setAlarm, disableAlarm: disableAlarm)
        advance.invoke(alarmId: alarmId)

        XCTAssertEqual(repo.getAlarm(alarmId: alarmId)?.isAlarmEnabled, false)
        XCTAssertTrue(scheduler.cancelledAlarms.contains(alarmId))
        XCTAssertTrue(scheduler.setAlarmCalls.isEmpty)
    }

    func testAdvanceRepeatingAlarmSchedulesNextOccurrence() {
        let repo = FakeAlarmsRepository()
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 31))
        let alarmId = try! repo.addOrEditAlarm(makeTestAlarm(
            hour: 7,
            minute: 30,
            isEnabled: true,
            repeatingMode: .days([.monday, .saturday]),
            nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30)
        ))

        let setAlarm = SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let disableAlarm = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(alarmsRepository: repo, setAlarm: setAlarm, disableAlarm: disableAlarm)
        advance.invoke(alarmId: alarmId)

        let expectedMonday = TestTime.millis(year: 2026, month: 10, day: 19, hour: 7, minute: 30)
        XCTAssertEqual(scheduler.setAlarmCalls.count, 1)
        XCTAssertEqual(scheduler.setAlarmCalls.first?.timeInMillis, expectedMonday)
        XCTAssertEqual(scheduler.setAlarmCalls.first?.isSnooze, false)
        XCTAssertEqual(repo.getAlarm(alarmId: alarmId)?.isAlarmEnabled, true)
    }

    // MARK: - CanManipulateAlarm (Cancellation Lock)

    func testCanManipulateAlarmUnlockedCases() {
        let repo = FakeAlarmsRepository()
        let now = TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 0)
        let clock = FixedClock(date: now)
        let check = CanManipulateAlarm(alarmsRepository: repo, clock: clock)

        XCTAssertFalse(check.invoke(alarmId: 999))

        let cases: [(Bool, Bool, Int)] = [
            (false, true, 30),
            (true, false, 30),
            (true, true, 0)
        ]
        for (usingCode, enabled, lock) in cases {
            let id = try! repo.addOrEditAlarm(makeTestAlarm(
                isEnabled: enabled,
                nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 6, minute: 59),
                isUsingCode: usingCode,
                cancelLockDurationInMinutes: lock
            ))
            XCTAssertTrue(check.invoke(alarmId: id))
        }
    }

    func testCanManipulateAlarmBoundaries() {
        let repo = FakeAlarmsRepository()
        let now = TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 0)
        let clock = FixedClock(date: now)
        let check = CanManipulateAlarm(alarmsRepository: repo, clock: clock)

        let farId = try! repo.addOrEditAlarm(makeTestAlarm(nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 8, minute: 15)))
        XCTAssertTrue(check.invoke(alarmId: farId))

        let exactId = try! repo.addOrEditAlarm(makeTestAlarm(nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30)))
        XCTAssertTrue(check.invoke(alarmId: exactId))

        let insideId = try! repo.addOrEditAlarm(makeTestAlarm(nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 10)))
        XCTAssertFalse(check.invoke(alarmId: insideId))

        // One second short of lock window
        clock.setNow(TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 0, second: 1))
        XCTAssertFalse(check.invoke(alarmId: exactId))
    }

    // MARK: - CopyAlarm

    func testCopyAlarmPreservesSettingsAndResetsRuntimeState() throws {
        let repo = FakeAlarmsRepository()
        let storage = FakeAlarmRingtoneStorage()
        let copy = CopyAlarm(alarmsRepository: repo, alarmRingtoneStorage: storage)

        let sourceId = try repo.addOrEditAlarm(makeTestAlarm(
            hour: 8,
            minute: 15,
            isEnabled: true,
            isRunning: true,
            repeatingMode: .days([.monday, .wednesday]),
            numberOfSnoozes: 3,
            numberOfSnoozesLeft: 1,
            isAlarmSnoozed: true,
            nextSnoozedAlarmTimeInMillis: 5000,
            assignedCode: Code(codeId: 7, value: "kitchen-qr", name: "Kitchen"),
            skipAlarmUntilTimeInMillis: 1000
        ))

        copy.invoke(alarmId: sourceId)

        let all = repo.getAllAlarms()
        XCTAssertEqual(all.count, 2)
        let copied = all.first { $0.alarmId != sourceId }!
        XCTAssertFalse(copied.isAlarmEnabled)
        XCTAssertFalse(copied.isAlarmRunning)
        XCTAssertNil(copied.skipAlarmUntilTimeInMillis)
        XCTAssertEqual(copied.snoozeConfig.numberOfSnoozesLeft, 3)
        XCTAssertFalse(copied.snoozeConfig.isAlarmSnoozed)
        XCTAssertNil(copied.snoozeConfig.nextSnoozedAlarmTimeInMillis)
        XCTAssertEqual(copied.alarmHourOfDay, 8)
        XCTAssertEqual(copied.alarmMinute, 15)
    }

    func testCopyAlarmDuplicatesOrFallsBackCustomRingtone() throws {
        let repo = FakeAlarmsRepository()
        let storage = FakeAlarmRingtoneStorage()
        let copy = CopyAlarm(alarmsRepository: repo, alarmRingtoneStorage: storage)

        let sourceId = try repo.addOrEditAlarm(makeTestAlarm(
            ringtone: .customSound,
            customRingtoneUriString: "file:///source-ringtone"
        ))

        // Duplication fails -> fallback to gentleGuitar
        storage.duplicateShouldSucceed = false
        copy.invoke(alarmId: sourceId)
        let fallbackCopy = repo.getAllAlarms().first { $0.alarmId != sourceId }!
        XCTAssertEqual(fallbackCopy.ringtone, .gentleGuitar)
        XCTAssertNil(fallbackCopy.customRingtoneUriString)

        // Duplication succeeds
        storage.duplicateShouldSucceed = true
        copy.invoke(alarmId: sourceId)
        let successCopy = repo.getAllAlarms().first { $0.alarmId != sourceId && $0.alarmId != fallbackCopy.alarmId }!
        XCTAssertEqual(successCopy.customRingtoneUriString, "file:///ringtones/\(successCopy.alarmId)")
    }

    // MARK: - DeleteAlarm & DisableAlarm

    func testDeleteAlarmCancelsRemovesRingtoneAndCleansCodes() throws {
        let repo = FakeAlarmsRepository()
        let codes = FakeCodesRepository()
        let scheduler = MockAlarmScheduler()
        let storage = FakeAlarmRingtoneStorage()
        let delete = DeleteAlarm(alarmsRepository: repo, codesRepository: codes, alarmScheduler: scheduler, alarmRingtoneStorage: storage)

        let id = try repo.addOrEditAlarm(makeTestAlarm(customRingtoneUriString: "uri"))
        delete.invoke(alarmId: id)

        XCTAssertNil(repo.getAlarm(alarmId: id))
        XCTAssertTrue(scheduler.cancelledAlarms.contains(id))
        XCTAssertTrue(storage.deleteCalls.contains(id))
        XCTAssertEqual(codes.cleanupCount, 1)
    }

    func testDisableAlarmClearsEnabledAndSnoozedFlags() throws {
        let repo = FakeAlarmsRepository()
        let scheduler = MockAlarmScheduler()
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)

        let id = try repo.addOrEditAlarm(makeTestAlarm(
            isEnabled: true,
            isAlarmSnoozed: true,
            nextSnoozedAlarmTimeInMillis: 1000
        ))
        disable.invoke(alarmId: id)

        let stored = repo.getAlarm(alarmId: id)!
        XCTAssertFalse(stored.isAlarmEnabled)
        XCTAssertFalse(stored.snoozeConfig.isAlarmSnoozed)
        XCTAssertTrue(scheduler.cancelledAlarms.contains(id))

        // Missing alarm still cancels scheduled alarm
        disable.invoke(alarmId: 42)
        XCTAssertTrue(scheduler.cancelledAlarms.contains(42))
    }

    // MARK: - DismissAlarm (All Reasons & Emergency Branches)

    func testDismissAlarmStoppedWithoutCodeAndCodeScanned() {
        let repo = FakeAlarmsRepository()
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let userRepo = FakeUserDataRepository()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 32))
        let setAlarm = SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(alarmsRepository: repo, setAlarm: setAlarm, disableAlarm: disable)
        let dismiss = DismissAlarm(alarmsRepository: repo, disableAlarm: disable, advanceAlarmToNextOccurrence: advance, userDataRepository: userRepo)

        // Missing alarm
        XCTAssertEqual(dismiss.invoke(alarmId: 99, reason: .codeScanned), .finished)
        XCTAssertTrue(scheduler.cancelledAlarms.contains(99))

        // Snoozed repeating alarm
        let repeatingId = try! repo.addOrEditAlarm(makeTestAlarm(
            hour: 7,
            minute: 30,
            repeatingMode: .days([.monday, .saturday]),
            isAlarmSnoozed: true,
            nextSnoozedAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 40)
        ))
        let res = dismiss.invoke(alarmId: repeatingId, reason: .stoppedWithoutCode)
        XCTAssertEqual(res, .finished)
        XCTAssertEqual(repo.getAlarm(alarmId: repeatingId)?.snoozeConfig.isAlarmSnoozed, false)
        XCTAssertEqual(scheduler.setAlarmCalls.last?.timeInMillis, TestTime.millis(year: 2026, month: 10, day: 19, hour: 7, minute: 30))
    }

    func testDismissAlarmCodeScannedBeforeAlarmFiredSkipsCurrentOccurrence() {
        let repo = FakeAlarmsRepository()
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let userRepo = FakeUserDataRepository()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 10))
        let setAlarm = SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(alarmsRepository: repo, setAlarm: setAlarm, disableAlarm: disable)
        let dismiss = DismissAlarm(alarmsRepository: repo, disableAlarm: disable, advanceAlarmToNextOccurrence: advance, userDataRepository: userRepo)

        let repeatingId = try! repo.addOrEditAlarm(makeTestAlarm(
            hour: 7,
            minute: 30,
            isEnabled: true,
            repeatingMode: .days([.monday, .saturday]),
            nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30)
        ))

        let result = dismiss.invoke(alarmId: repeatingId, reason: .codeScannedBeforeAlarmFired)
        XCTAssertEqual(result, .finished)
        XCTAssertEqual(repo.getAlarm(alarmId: repeatingId)?.isAlarmEnabled, true)
        XCTAssertEqual(scheduler.setAlarmCalls.last?.timeInMillis, TestTime.millis(year: 2026, month: 10, day: 19, hour: 7, minute: 30))
    }

    func testDismissAlarmEmergencyTaskBranches() {
        let repo = FakeAlarmsRepository()
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let userRepo = FakeUserDataRepository()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 32))
        let setAlarm = SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(alarmsRepository: repo, setAlarm: setAlarm, disableAlarm: disable)
        let dismiss = DismissAlarm(alarmsRepository: repo, disableAlarm: disable, advanceAlarmToNextOccurrence: advance, userDataRepository: userRepo)

        // Repeating + emergency disables repeating = true
        userRepo.disableRepeating = true
        let repId = try! repo.addOrEditAlarm(makeTestAlarm(
            isEnabled: true,
            repeatingMode: .days([.monday, .saturday])
        ))
        let res1 = dismiss.invoke(alarmId: repId, reason: .emergencyTaskCompleted)
        XCTAssertEqual(res1, .repeatingAlarmDisabled)
        XCTAssertEqual(repo.getAlarm(alarmId: repId)?.isAlarmEnabled, false)

        // Repeating + snoozed + emergency keeps repeating = false
        userRepo.disableRepeating = false
        let snoozedRepId = try! repo.addOrEditAlarm(makeTestAlarm(
            hour: 7,
            minute: 30,
            repeatingMode: .days([.monday, .saturday]),
            isAlarmSnoozed: true,
            nextSnoozedAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 40)
        ))
        let res2 = dismiss.invoke(alarmId: snoozedRepId, reason: .emergencyTaskCompleted)
        XCTAssertEqual(res2, .finished)
        XCTAssertEqual(repo.getAlarm(alarmId: snoozedRepId)?.snoozeConfig.isAlarmSnoozed, false)
    }

    // MARK: - SnoozeAlarm

    func testSnoozeAlarmDecrementsRemainingAndSchedules() throws {
        let repo = FakeAlarmsRepository()
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 30, second: 45))
        let snooze = SnoozeAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)

        let id = try repo.addOrEditAlarm(makeTestAlarm(
            numberOfSnoozes: 2,
            snoozeDurationInMinutes: 10,
            numberOfSnoozesLeft: 2,
            isAlarmSnoozed: false
        ))

        let result = snooze.invoke(alarmId: id, isReschedulingCurrentOrMissedSnooze: false)
        XCTAssertEqual(result, .snoozed)

        let stored = repo.getAlarm(alarmId: id)!
        XCTAssertEqual(stored.snoozeConfig.numberOfSnoozesLeft, 1)
        XCTAssertTrue(stored.snoozeConfig.isAlarmSnoozed)
        let expectedSnooze = TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 40)
        XCTAssertEqual(stored.snoozeConfig.nextSnoozedAlarmTimeInMillis, expectedSnooze)
        XCTAssertEqual(scheduler.setAlarmCalls.last?.timeInMillis, expectedSnooze)
        XCTAssertEqual(scheduler.setAlarmCalls.last?.isSnooze, true)
        XCTAssertEqual(notifier.upcomingNotifications.last?.isSnooze, true)
    }

    func testSnoozeAlarmReturnsNotAvailableWhenExhausted() throws {
        let repo = FakeAlarmsRepository()
        let snooze = SnoozeAlarm(
            alarmScheduler: MockAlarmScheduler(),
            alarmNotifier: MockAlarmNotifier(),
            alarmsRepository: repo,
            clock: FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 30))
        )

        let id = try repo.addOrEditAlarm(makeTestAlarm(numberOfSnoozesLeft: 0, isAlarmSnoozed: false))
        XCTAssertEqual(snooze.invoke(alarmId: id, isReschedulingCurrentOrMissedSnooze: false), .notAvailable)
    }

    // MARK: - RescheduleAlarms

    func testRescheduleAlarmsDisablesAllWhenExactNotAllowed() throws {
        let repo = FakeAlarmsRepository()
        let scheduler = MockAlarmScheduler(canScheduleExactAlarmsFlag: false)
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 0))
        let setAlarm = SetAlarm(alarmScheduler: scheduler, alarmNotifier: MockAlarmNotifier(), alarmsRepository: repo, clock: clock)
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(alarmsRepository: repo, setAlarm: setAlarm, disableAlarm: disable)
        let snooze = SnoozeAlarm(alarmScheduler: scheduler, alarmNotifier: MockAlarmNotifier(), alarmsRepository: repo, clock: clock)
        let reschedule = RescheduleAlarms(
            alarmsRepository: repo,
            alarmScheduler: scheduler,
            alarmNotifier: MockAlarmNotifier(),
            userDataRepository: FakeUserDataRepository(),
            setAlarm: setAlarm,
            disableAlarm: disable,
            snoozeAlarm: snooze,
            advanceAlarmToNextOccurrence: advance,
            clock: clock
        )

        let id = try repo.addOrEditAlarm(makeTestAlarm(isEnabled: true))
        reschedule.invoke()
        XCTAssertEqual(repo.getAlarm(alarmId: id)?.isAlarmEnabled, false)
    }

    func testRescheduleAlarmsNotifiesWhenMissedOverFiveMinutes() throws {
        let repo = FakeAlarmsRepository()
        let scheduler = MockAlarmScheduler()
        let notifier = MockAlarmNotifier()
        let userRepo = FakeUserDataRepository()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 8, minute: 0))
        let setAlarm = SetAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(alarmsRepository: repo, setAlarm: setAlarm, disableAlarm: disable)
        let snooze = SnoozeAlarm(alarmScheduler: scheduler, alarmNotifier: notifier, alarmsRepository: repo, clock: clock)
        let reschedule = RescheduleAlarms(
            alarmsRepository: repo,
            alarmScheduler: scheduler,
            alarmNotifier: notifier,
            userDataRepository: userRepo,
            setAlarm: setAlarm,
            disableAlarm: disable,
            snoozeAlarm: snooze,
            advanceAlarmToNextOccurrence: advance,
            clock: clock
        )

        let id = try repo.addOrEditAlarm(makeTestAlarm(
            isEnabled: true,
            repeatingMode: .days([.monday, .saturday]),
            nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30)
        ))
        reschedule.invoke(rescheduleAlarmsIfMissedByFiveMinutes: true)

        XCTAssertEqual(notifier.missedAlarmNotificationsCount, 1)
        XCTAssertTrue(userRepo.isAlarmMissedDetected)
        XCTAssertEqual(scheduler.setAlarmCalls.last?.timeInMillis, TestTime.millis(year: 2026, month: 10, day: 19, hour: 7, minute: 30))
        XCTAssertNotNil(repo.getAlarm(alarmId: id))
    }

    // MARK: - GetNextAlarmPriority

    func testGetNextAlarmPrefersSnoozedOnEqualTimestamp() throws {
        let repo = FakeAlarmsRepository()
        let nowMillis = TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30)
        _ = try repo.addOrEditAlarm(makeTestAlarm(
            isEnabled: true,
            nextAlarmTimeInMillis: nowMillis
        ))
        let snoozedAlarmId = try repo.addOrEditAlarm(makeTestAlarm(
            isEnabled: true,
            nextAlarmTimeInMillis: nowMillis + 10_000,
            isAlarmSnoozed: true,
            nextSnoozedAlarmTimeInMillis: nowMillis
        ))

        let getNext = GetNextAlarm(alarmsRepository: repo)
        let next = getNext.invoke()

        XCTAssertEqual(next?.timeInMillis, nowMillis)
        if case .snoozed = next {
            // expected
        } else {
            XCTFail("Expected snoozed alarm to take priority on equal timestamp, snoozedId=\(snoozedAlarmId)")
        }
    }

    // MARK: - SetNextAlarmSkipped

    func testSetNextAlarmSkippedUpdatesSkipAndReschedules() throws {
        let repo = FakeAlarmsRepository()
        let scheduler = MockAlarmScheduler()
        let clock = FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 6, minute: 0))
        let setAlarm = SetAlarm(alarmScheduler: scheduler, alarmNotifier: MockAlarmNotifier(), alarmsRepository: repo, clock: clock)
        let disable = DisableAlarm(alarmScheduler: scheduler, alarmsRepository: repo)
        let advance = AdvanceAlarmToNextOccurrence(alarmsRepository: repo, setAlarm: setAlarm, disableAlarm: disable)
        let snooze = SnoozeAlarm(alarmScheduler: scheduler, alarmNotifier: MockAlarmNotifier(), alarmsRepository: repo, clock: clock)
        let reschedule = RescheduleAlarms(
            alarmsRepository: repo,
            alarmScheduler: scheduler,
            alarmNotifier: MockAlarmNotifier(),
            userDataRepository: FakeUserDataRepository(),
            setAlarm: setAlarm,
            disableAlarm: disable,
            snoozeAlarm: snooze,
            advanceAlarmToNextOccurrence: advance,
            clock: clock
        )
        let setSkipped = SetNextAlarmSkipped(alarmsRepository: repo, alarmScheduler: scheduler, rescheduleAlarms: reschedule)

        let id = try repo.addOrEditAlarm(makeTestAlarm(
            hour: 7,
            minute: 30,
            isEnabled: true,
            repeatingMode: .days([.monday, .saturday]),
            nextAlarmTimeInMillis: TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30)
        ))

        setSkipped.invoke(alarmId: id, skipped: true)

        XCTAssertEqual(repo.getAlarm(alarmId: id)?.skipAlarmUntilTimeInMillis, TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30))
        XCTAssertEqual(scheduler.setAlarmCalls.last?.timeInMillis, TestTime.millis(year: 2026, month: 10, day: 19, hour: 7, minute: 30))
    }

    // MARK: - AlarmDeliveryValidator

    func testAlarmDeliveryValidatorTolerances() {
        let baseMillis = TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30)
        let clock = FixedClock(date: Date(epochMillis: baseMillis))
        let validator = AlarmDeliveryValidator(clock: clock)
        let alarm = makeTestAlarm(nextAlarmTimeInMillis: baseMillis)

        XCTAssertEqual(validator.validate(alarm: nil, isSnoozeAlarm: false), .stopEarly)
        XCTAssertEqual(validator.validate(alarm: alarm, isSnoozeAlarm: false), .ring(waitMillis: 0))

        // Early within 5s tolerance -> waits remaining
        clock.setNow(Date(epochMillis: baseMillis - 3000))
        XCTAssertEqual(validator.validate(alarm: alarm, isSnoozeAlarm: false), .ring(waitMillis: 3000))

        // Too early (> 5s) -> stopEarly
        clock.setNow(Date(epochMillis: baseMillis - 5001))
        XCTAssertEqual(validator.validate(alarm: alarm, isSnoozeAlarm: false), .stopEarly)

        // Late by 10 minutes -> still rings
        clock.setNow(Date(epochMillis: baseMillis + 10 * 60 * 1000))
        XCTAssertEqual(validator.validate(alarm: alarm, isSnoozeAlarm: false), .ring(waitMillis: 0))

        // Late by > 10 minutes -> stopEarly
        clock.setNow(Date(epochMillis: baseMillis + 10 * 60 * 1000 + 1))
        XCTAssertEqual(validator.validate(alarm: alarm, isSnoozeAlarm: false), .stopEarly)
    }

    // MARK: - ResetUnavailableEmergencyRequiredMatches & ShouldShowWhatsNew

    func testResetUnavailableEmergencyRequiredMatches() {
        let userRepo = FakeUserDataRepository()
        let reset = ResetUnavailableEmergencyRequiredMatches(userDataRepository: userRepo)

        userRepo.requiredMatches = 333
        reset.invoke()
        XCTAssertEqual(userRepo.emergencyRequiredMatches, 50)

        userRepo.requiredMatches = 250
        reset.invoke()
        XCTAssertEqual(userRepo.emergencyRequiredMatches, 250)
    }

    func testShouldShowWhatsNew() {
        let userRepo = FakeUserDataRepository()
        let check = ShouldShowWhatsNew(userDataRepository: userRepo)

        XCTAssertFalse(check.invoke())
        userRepo.introFinished = true
        userRepo.whatsNewVersion = nil
        XCTAssertTrue(check.invoke())
        userRepo.whatsNewVersion = 99
        XCTAssertFalse(check.invoke())
    }
}
