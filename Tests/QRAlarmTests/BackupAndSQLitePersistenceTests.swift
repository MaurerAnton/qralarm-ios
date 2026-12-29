// SPDX-License-Identifier: GPL-3.0-only
import XCTest
import Foundation
@testable import QRAlarmCore

final class BackupAndSQLitePersistenceTests: XCTestCase {

    // MARK: - SQLite CRUD & Codes Management Round Trip

    func testSQLiteAlarmAndCodeFullRoundTrip() throws {
        let db = try QRAlarmDatabase(inMemory: true)
        let alarmsDao = SQLiteAlarmsDao(database: db)
        let codesDao = SQLiteCodesDao(database: db)
        let userRepo = SQLiteUserDataRepository(database: db)
        let codesRepo = SQLiteCodesRepository(codesDao: codesDao, preferences: userRepo)
        let alarmsRepo = SQLiteAlarmsRepository(alarmsDao: alarmsDao, codesDao: codesDao)

        let codeId = try codesRepo.findOrCreateCode(value: "kitchen-qr")
        try codesRepo.updateCodeName(codeId: codeId, name: "Kitchen Counter")

        var alarm = makeTestAlarm(
            hour: 6,
            minute: 45,
            isEnabled: true,
            repeatingMode: .days([.monday, .wednesday, .friday]),
            ringtone: .kalimba,
            alarmVolumeMode: .custom(volumePercentage: 75),
            vibrationIntensityPercentage: 80,
            isUsingCode: true,
            assignedCode: Code(codeId: codeId, value: "kitchen-qr", name: "Kitchen Counter"),
            isOpenCodeLinkEnabled: true,
            cancelLockDurationInMinutes: 30,
            isEmergencyTaskEnabled: true,
            alarmLabel: "Gym",
            gentleWakeUpDurationInSeconds: 30,
            temporaryMuteDurationInSeconds: 45,
            skipAlarmUntilTimeInMillis: 123456
        )
        alarm.customRingtoneUriString = "file:///custom/1"
        alarm.alarmVolumeMode = .custom(volumePercentage: 75)

        let alarmId = try alarmsRepo.addOrEditAlarm(alarm)
        XCTAssertGreaterThan(alarmId, 0)

        let loaded = alarmsRepo.getAlarm(alarmId: alarmId)
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.alarmHourOfDay, 6)
        XCTAssertEqual(loaded?.alarmMinute, 45)
        XCTAssertEqual(loaded?.repeatingMode, .days([.monday, .wednesday, .friday]))
        XCTAssertEqual(loaded?.ringtone, .kalimba)
        XCTAssertEqual(loaded?.alarmVolumeMode, .custom(volumePercentage: 75))
        XCTAssertEqual(loaded?.assignedCode?.name, "Kitchen Counter")
        XCTAssertEqual(loaded?.isOpenCodeLinkEnabled, true)
        XCTAssertEqual(loaded?.cancelLockDurationInMinutes, 30)
        XCTAssertEqual(loaded?.alarmLabel, "Gym")
        XCTAssertEqual(loaded?.gentleWakeUpDurationInSeconds, 30)
        XCTAssertEqual(loaded?.temporaryMuteDurationInSeconds, 45)
        XCTAssertEqual(loaded?.skipAlarmUntilTimeInMillis, 123456)

        // Update mutation helpers
        try alarmsRepo.setAlarmEnabled(alarmId: alarmId, enabled: false)
        XCTAssertEqual(alarmsRepo.getAlarm(alarmId: alarmId)?.isAlarmEnabled, false)

        try alarmsRepo.setAlarmRunning(alarmId: alarmId, running: true)
        XCTAssertEqual(alarmsRepo.getAlarm(alarmId: alarmId)?.isAlarmRunning, true)

        try alarmsRepo.setAlarmSnoozed(alarmId: alarmId, snoozed: true)
        XCTAssertEqual(alarmsRepo.getAlarm(alarmId: alarmId)?.snoozeConfig.isAlarmSnoozed, true)
        try alarmsRepo.setAlarmSnoozed(alarmId: alarmId, snoozed: false)
        XCTAssertNil(alarmsRepo.getAlarm(alarmId: alarmId)?.snoozeConfig.nextSnoozedAlarmTimeInMillis)

        try alarmsRepo.setAvailableSnoozes(alarmId: alarmId, availableSnoozes: 1)
        XCTAssertEqual(alarmsRepo.getAlarm(alarmId: alarmId)?.snoozeConfig.numberOfSnoozesLeft, 1)

        try alarmsRepo.setAlarmRingtone(alarmId: alarmId, ringtone: .airHorn)
        XCTAssertEqual(alarmsRepo.getAlarm(alarmId: alarmId)?.ringtone, .airHorn)

        try alarmsRepo.setAlarmRingtoneUri(alarmId: alarmId, uri: nil)
        XCTAssertNil(alarmsRepo.getAlarm(alarmId: alarmId)?.customRingtoneUriString)

        // Unreferenced code cleanup
        let orphanId = try codesRepo.findOrCreateCode(value: "orphan-qr")
        try codesRepo.setDefaultAlarmCode(value: "default-qr", name: "Default")
        try codesRepo.cleanupUnreferencedCodes()
        XCTAssertNil(codesRepo.getCode(codeId: orphanId))
        XCTAssertNotNil(codesRepo.getDefaultAlarmCode())

        // Delete alarm cleans up code on next cleanup
        try alarmsRepo.deleteAlarm(alarmId: alarmId)
        XCTAssertNil(alarmsRepo.getAlarm(alarmId: alarmId))
        try codesRepo.cleanupUnreferencedCodes()
        XCTAssertNil(codesRepo.getCode(codeId: codeId))
    }

    func testSQLiteUserPreferencesPersistenceAcrossReload() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("qralarm_prefs_test_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let dbURL = tempDir.appendingPathComponent("test.sqlite")

        do {
            let db = try QRAlarmDatabase(path: dbURL.path)
            let repo = SQLiteUserDataRepository(database: db)
            repo.setIntroductionFinished(finished: true)
            repo.setOptimizationGuideState(state: .hasBeenSeen)
            repo.setTemporaryScannedCode(code: "abc")
            repo.setAlarmMissedDetected(detected: true)
            repo.setNextRatePromptTimeInMillis(promptTime: 123456)
            repo.setEmergencySliderRange(range: 0...75)
            repo.setEmergencyRequiredMatches(matches: 250)
            repo.setEmergencyDisableRepeatingAlarms(disable: false)
            repo.setTheme(theme: .dynamic)
            repo.setWhatsNewLastShownVersionCode(versionCode: 99)
            repo.setDefaultAlarmCodeId(77)
            repo.setHasMigratedDefaultAlarmCode(migrated: true)
        }

        let reopenedDB = try QRAlarmDatabase(path: dbURL.path)
        let reopened = SQLiteUserDataRepository(database: reopenedDB)
        XCTAssertTrue(reopened.isIntroductionFinished)
        XCTAssertEqual(reopened.optimizationGuideState, .hasBeenSeen)
        XCTAssertEqual(reopened.temporaryScannedCode, "abc")
        XCTAssertTrue(reopened.isAlarmMissedDetected)
        XCTAssertEqual(reopened.nextRatePromptTimeInMillis, 123456)
        XCTAssertEqual(reopened.emergencySliderRange, 0...75)
        XCTAssertEqual(reopened.emergencyRequiredMatches, 250)
        XCTAssertFalse(reopened.isEmergencyDisableRepeatingAlarmsEnabled)
        XCTAssertEqual(reopened.theme, .dynamic)
        XCTAssertEqual(reopened.whatsNewLastShownVersionCode, 99)
        XCTAssertEqual(reopened.getDefaultAlarmCodeId(), 77)
        XCTAssertTrue(reopened.getHasMigratedDefaultAlarmCode())
    }

    // MARK: - Backup Mappers

    func testBackupMappersRoundTripAndFallbacks() {
        let entity = AlarmEntity(
            alarmId: 3,
            alarmHourOfDay: 8,
            alarmMinute: 20,
            isAlarmEnabled: true,
            isAlarmRunning: false,
            nextAlarmTimeInMillis: 999,
            repeatingAlarmDays: "MONDAY, FRIDAY",
            numberOfSnoozes: 2,
            snoozeDurationInMinutes: 5,
            numberOfSnoozesLeft: 2,
            isAlarmSnoozed: false,
            nextSnoozedAlarmTimeInMillis: nil,
            ringtone: "AIR_HORN",
            customRingtoneUriString: "file:///r",
            alarmVolumePercentage: 60,
            vibrationIntensityPercentage: 0,
            isUsingCode: true,
            assignedCodeId: 11,
            isOpenCodeLinkEnabled: true,
            cancelLockDurationInMinutes: 30,
            isEmergencyTaskEnabled: false,
            alarmLabel: "Work",
            gentleWakeUpDurationInSeconds: 30,
            temporaryMuteDurationInSeconds: 15,
            skipAlarmUntilTimeInMillis: 123
        )

        let backupAlarm = entity.toBackupAlarm()
        XCTAssertTrue(backupAlarm.hasCustomRingtoneFile)
        XCTAssertEqual(backupAlarm.repeatingAlarmDays, "MONDAY, FRIDAY")

        let dto = backupAlarm.toAlarmDto()
        XCTAssertEqual(dto.repeatingAlarmDays, ["MONDAY", "FRIDAY"])
        XCTAssertFalse(dto.areVibrationsEnabled)

        let decoded = dto.toBackupAlarm()
        XCTAssertEqual(decoded.repeatingAlarmDays, "MONDAY, FRIDAY")
        XCTAssertEqual(decoded.vibrationIntensityPercentage, 0)
        XCTAssertEqual(decoded.ringtone, "AIR_HORN")

        // Unknown day names dropped, empty resulting string becomes nil
        let unknownDaysDto = AlarmDto(
            alarmId: 4,
            alarmHourOfDay: 9,
            alarmMinute: 0,
            nextAlarmTimeInMillis: 100,
            repeatingAlarmDays: ["FUNDAY", "CATURDAY"],
            numberOfSnoozes: 1,
            snoozeDurationInMinutes: 2,
            ringtone: "UNKNOWN_RINGTONE",
            hasCustomRingtoneFile: false,
            alarmVolumePercentage: 0,
            areVibrationsEnabled: true,
            vibrationIntensityPercentage: 150,
            isUsingCode: false,
            assignedCodeId: nil,
            isOpenCodeLinkEnabled: nil,
            cancelLockDurationInMinutes: nil,
            isEmergencyTaskEnabled: nil,
            alarmLabel: nil,
            gentleWakeUpDurationInSeconds: nil,
            temporaryMuteDurationInSeconds: nil
        )
        let fallback = unknownDaysDto.toBackupAlarm()
        XCTAssertNil(fallback.repeatingAlarmDays)
        XCTAssertEqual(fallback.ringtone, Alarm.Ringtone.gentleGuitar.rawValue)
        XCTAssertEqual(fallback.vibrationIntensityPercentage, 100)
        XCTAssertEqual(fallback.cancelLockDurationInMinutes, 60)
        XCTAssertTrue(fallback.isEmergencyTaskEnabled)
    }

    // MARK: - CreateBackup & RestoreBackup (Fakes)

    func testCreateBackupWritesFullBundle() {
        let alarmsRepo = FakeAlarmsRepository()
        let codesRepo = FakeCodesRepository()
        let userRepo = FakeUserDataRepository()
        let storage = FakeAlarmRingtoneStorage()
        let backupRepo = StubBackupRepository(alarmsRepo: alarmsRepo, codesRepo: codesRepo)
        let codec = FakeBackupCodec()

        let codeId = try! codesRepo.findOrCreateCode(value: "qr-1")
        codesRepo.defaultCodeId = codeId
        _ = try! alarmsRepo.addOrEditAlarm(makeTestAlarm(assignedCode: Code(codeId: codeId, value: "qr-1", name: nil)))
        userRepo.setTheme(theme: .dynamic)

        let create = CreateBackup(
            backupRepository: backupRepo,
            codesRepository: codesRepo,
            userDataRepository: userRepo,
            alarmRingtoneStorage: storage,
            backupCodec: codec
        )

        let result = create.invoke(destinationUriString: "file:///backup.qralarmbackup")
        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(codec.writtenBundles.count, 1)
        XCTAssertEqual(codec.writtenBundles.first?.alarms.count, 1)
        XCTAssertEqual(codec.writtenBundles.first?.codes.count, 1)
        XCTAssertEqual(codec.writtenBundles.first?.preferences.defaultAlarmCodeId, codeId)
        XCTAssertEqual(codec.writtenBundles.first?.preferences.theme, .dynamic)
    }

    func testRestoreBackupRemapsIdsRestoresRingtonesAndPreferences() {
        let alarmsRepo = FakeAlarmsRepository()
        let codesRepo = FakeCodesRepository()
        let userRepo = FakeUserDataRepository()
        let storage = FakeAlarmRingtoneStorage()
        let scheduler = MockAlarmScheduler()
        let backupRepo = StubBackupRepository(alarmsRepo: alarmsRepo, codesRepo: codesRepo)
        let codec = FakeBackupCodec()

        let oldAlarmId = try! alarmsRepo.addOrEditAlarm(makeTestAlarm())
        storage.writeForAlarm(alarmId: oldAlarmId, data: Data("old".utf8))

        let reader = StubBackupReader(
            metadata: BackupMetadata(createdAtEpochMillis: 123, applicationId: "com.maureranton.qralarm", versionCode: 99, versionName: "2.11.10"),
            bundle: BackupBundle(
                alarms: [
                    BackupAlarm(
                        alarmId: 10,
                        alarmHourOfDay: 5,
                        alarmMinute: 30,
                        nextAlarmTimeInMillis: 0,
                        repeatingAlarmDays: "MONDAY",
                        numberOfSnoozes: 3,
                        snoozeDurationInMinutes: 10,
                        ringtone: "CUSTOM_SOUND",
                        hasCustomRingtoneFile: true,
                        alarmVolumePercentage: 40,
                        vibrationIntensityPercentage: 100,
                        isUsingCode: true,
                        assignedCodeId: 20,
                        isOpenCodeLinkEnabled: false,
                        cancelLockDurationInMinutes: 60,
                        isEmergencyTaskEnabled: true,
                        alarmLabel: "Restored",
                        gentleWakeUpDurationInSeconds: 10,
                        temporaryMuteDurationInSeconds: 0
                    )
                ],
                codes: [BackupCode(codeId: 20, value: "restored-qr", name: "Hallway")],
                preferences: BackupPreferences(
                    defaultAlarmCodeId: 20,
                    emergencySliderRange: 0...50,
                    emergencyRequiredMatches: 100,
                    emergencyDisableRepeatingAlarms: false,
                    theme: .dynamic
                )
            )
        )
        reader.ringtoneData[10] = Data("ringtone-bytes".utf8)
        codec.nextReader = reader

        let restore = RestoreBackup(
            backupRepository: backupRepo,
            alarmsRepository: alarmsRepo,
            codesRepository: codesRepo,
            userDataRepository: userRepo,
            alarmRingtoneStorage: storage,
            alarmScheduler: scheduler,
            backupCodec: codec
        )

        let result = restore.invoke(sourceUriString: "file:///restore.qralarmbackup")
        XCTAssertTrue(result.isSuccess)
        XCTAssertTrue(reader.closed)
        XCTAssertTrue(scheduler.cancelledAlarms.contains(oldAlarmId))
        XCTAssertTrue(storage.deleteCalls.contains(oldAlarmId))

        // Restored alarms are left switched off
        let restoredAlarms = alarmsRepo.getAllAlarms()
        XCTAssertEqual(restoredAlarms.count, 1)
        XCTAssertEqual(restoredAlarms.first?.isAlarmEnabled, false)
        XCTAssertEqual(restoredAlarms.first?.assignedCode?.name, "Hallway")

        // Ringtone unpacked
        let restoredId = restoredAlarms.first!.alarmId
        XCTAssertEqual(storage.openForAlarm(alarmId: restoredId), Data("ringtone-bytes".utf8))
        XCTAssertEqual(restoredAlarms.first?.customRingtoneUriString, "file:///ringtones/\(restoredId)")

        // Preferences restored
        XCTAssertEqual(userRepo.theme, .dynamic)
        XCTAssertEqual(userRepo.emergencySliderRange, 0...50)
        XCTAssertEqual(userRepo.emergencyRequiredMatches, 100)
        XCTAssertFalse(userRepo.isEmergencyDisableRepeatingAlarmsEnabled)
        XCTAssertEqual(codesRepo.getDefaultAlarmCode()?.value, "restored-qr")
    }

    func testRestoreBackupErrorMapping() {
        let codec = FakeBackupCodec()
        let restore = RestoreBackup(
            backupRepository: StubBackupRepository(alarmsRepo: FakeAlarmsRepository(), codesRepo: FakeCodesRepository()),
            alarmsRepository: FakeAlarmsRepository(),
            codesRepository: FakeCodesRepository(),
            userDataRepository: FakeUserDataRepository(),
            alarmRingtoneStorage: FakeAlarmRingtoneStorage(),
            alarmScheduler: MockAlarmScheduler(),
            backupCodec: codec
        )

        codec.openError = BackupFormatException.notAQRAlarmBackup
        XCTAssertEqual(restore.invoke(sourceUriString: "bad"), .error(.notAQRAlarmBackup))

        codec.openError = BackupFormatException.unsupportedFormatVersion(fileFormatVersion: 5)
        XCTAssertEqual(restore.invoke(sourceUriString: "future"), .error(.unsupportedFormatVersion(fileFormatVersion: 5, supportedFormatVersion: 1)))

        codec.openError = NSError(domain: "io", code: 1)
        XCTAssertEqual(restore.invoke(sourceUriString: "ioerr"), .error(.ioFailure))
    }

    // MARK: - Storage Diagnostics

    func testStorageDiagnosticsAndOrphanRepair() throws {
        let container = AppContainer.makeInMemory()
        _ = try container.alarmsRepository.addOrEditAlarm(makeTestAlarm(isEnabled: true, isRunning: false))
        _ = try container.alarmsRepository.addOrEditAlarm(makeTestAlarm(isEnabled: false, isRunning: false))

        let diagnostics = StorageDiagnosticsEngine(
            database: container.database,
            alarmsRepository: container.alarmsRepository,
            codesRepository: container.codesRepository,
            userDataRepository: container.userDataRepository
        )

        let report = diagnostics.runDiagnostics()
        XCTAssertTrue(report.integrityPassed)
        XCTAssertEqual(report.totalAlarms, 2)
        XCTAssertEqual(report.enabledAlarms, 1)
        let summary = diagnostics.exportHumanReadableSummary()
        XCTAssertTrue(summary.contains("QRAlarm Storage Diagnostics"))
    }

    // MARK: - AlarmValidator & Query Engine

    func testAlarmValidatorAndNormalization() {
        let invalid = makeTestAlarm(
            hour: 25,
            minute: 60,
            vibrationIntensityPercentage: 150,
            nextAlarmTimeInMillis: 0
        )
        let errors = AlarmValidator.validate(alarm: invalid)
        XCTAssertTrue(errors.contains(.hourOutOfRange(25)))
        XCTAssertTrue(errors.contains(.minuteOutOfRange(60)))
        XCTAssertTrue(errors.contains(.vibrationOutOfRange(150)))

        let normalized = AlarmValidator.normalized(invalid)
        XCTAssertEqual(normalized.alarmHourOfDay, 23)
        XCTAssertEqual(normalized.alarmMinute, 59)
        XCTAssertEqual(normalized.vibrationIntensityPercentage, 100)
    }

    func testAlarmQueryFilterAndSort() {
        let a = makeTestAlarm(alarmId: 1, hour: 8, minute: 0, isEnabled: true, alarmLabel: "Work")
        let b = makeTestAlarm(alarmId: 2, hour: 6, minute: 30, isEnabled: false, alarmLabel: "Gym")
        let c = makeTestAlarm(alarmId: 3, hour: 7, minute: 15, isEnabled: true, isUsingCode: false, alarmLabel: "Lunch")

        XCTAssertEqual(AlarmQueryEngine.filter(alarms: [a, b, c], mode: .activeOnly).map(\.alarmId), [1, 3])
        XCTAssertEqual(AlarmQueryEngine.filter(alarms: [a, b, c], mode: .nonActiveOnly).map(\.alarmId), [2])
        XCTAssertEqual(AlarmQueryEngine.filter(alarms: [a, b, c], mode: .codeRequired).map(\.alarmId), [1, 2])
        XCTAssertEqual(AlarmQueryEngine.filter(alarms: [a, b, c], mode: .all, searchText: "gym").map(\.alarmId), [2])

        XCTAssertEqual(AlarmQueryEngine.sort(alarms: [a, b, c], order: .timeOfDayAscending).map(\.alarmId), [2, 3, 1])
        XCTAssertEqual(AlarmQueryEngine.sort(alarms: [a, b, c], order: .labelAlphabetical).map(\.alarmId), [2, 3, 1])

        let stats = AlarmSummaryStatistics.compute(from: [a, b, c])
        XCTAssertEqual(stats.totalCount, 3)
        XCTAssertEqual(stats.enabledCount, 2)
        XCTAssertEqual(stats.codeRequiredCount, 2)
    }

    func testDeepLinks() {
        XCTAssertEqual(QRAlarmDeepLink.parse(URL(string: "qralarm://new")!), .newAlarm)
        XCTAssertEqual(QRAlarmDeepLink.parse(URL(string: "qralarm://alarm/42")!), .editAlarm(alarmId: 42))
        XCTAssertEqual(QRAlarmDeepLink.parse(URL(string: "qralarm://scan/7")!), .disableScanner(alarmId: 7))
        XCTAssertEqual(QRAlarmDeepLink.parse(URL(string: "qralarm://codes")!), .codesManagement)
        XCTAssertNil(QRAlarmDeepLink.parse(URL(string: "https://example.com")!))
    }

    func testConflictDetection() {
        let a = makeTestAlarm(alarmId: 1, hour: 7, minute: 0, isEnabled: true)
        let b = makeTestAlarm(alarmId: 2, hour: 7, minute: 0, isEnabled: true)
        let c = makeTestAlarm(alarmId: 3, hour: 7, minute: 4, isEnabled: true)
        let d = makeTestAlarm(alarmId: 4, hour: 7, minute: 0, isEnabled: false)

        let overlaps = AlarmConflictDetector.detectExactOverlaps(alarms: [a, b, c, d])
        XCTAssertEqual(overlaps.count, 1)

        let closePairs = AlarmConflictDetector.detectClosePairs(alarms: [a, b, c, d], maxGapMinutes: 5)
        XCTAssertFalse(closePairs.isEmpty)
    }

    func testZipBackupCodecFullWriteAndRestoreThroughRealSQLiteAndFiles() throws {
        let repo = FakeAlarmsRepository()
        let codesRepo = FakeCodesRepository()
        let userRepo = FakeUserDataRepository()
        let storage = FakeAlarmRingtoneStorage()
        let backupRepo = StubBackupRepository(alarmsRepo: repo, codesRepo: codesRepo)
        let codec = ZipBackupCodec(appInfo: AppInfo(), clock: FixedClock(date: TestTime.date(year: 2026, month: 10, day: 17, hour: 7, minute: 0)))

        let codeId = try codesRepo.findOrCreateCode(value: "zip-code")
        codesRepo.defaultCodeId = codeId
        let alarmId = try repo.addOrEditAlarm(makeTestAlarm(
            hour: 6,
            minute: 15,
            repeatingMode: .days([.monday, .wednesday]),
            assignedCode: Code(codeId: codeId, value: "zip-code", name: "Desk"),
            alarmLabel: "Zip Test"
        ))
        storage.writeForAlarm(alarmId: alarmId, data: Data("custom-ringtone-data".utf8))
        try repo.setAlarmRingtoneUri(alarmId: alarmId, uri: "file:///ringtone/\(alarmId)")

        userRepo.setTheme(theme: .dynamic)
        userRepo.setEmergencySliderRange(range: 0...75)
        userRepo.setEmergencyRequiredMatches(matches: 100)
        userRepo.setEmergencyDisableRepeatingAlarms(disable: false)

        let create = CreateBackup(
            backupRepository: backupRepo,
            codesRepository: codesRepo,
            userDataRepository: userRepo,
            alarmRingtoneStorage: storage,
            backupCodec: codec
        )

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("qralarm_zip_test_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let backupURL = tempDir.appendingPathComponent("test.qralarmbackup")

        let createResult = create.invoke(destinationUriString: backupURL.absoluteString)
        XCTAssertTrue(createResult.isSuccess)
        XCTAssertTrue(FileManager.default.fileExists(atPath: backupURL.path))

        let scheduler = MockAlarmScheduler()
        let restore = RestoreBackup(
            backupRepository: backupRepo,
            alarmsRepository: repo,
            codesRepository: codesRepo,
            userDataRepository: userRepo,
            alarmRingtoneStorage: storage,
            alarmScheduler: scheduler,
            backupCodec: codec
        )

        let restoreResult = restore.invoke(sourceUriString: backupURL.absoluteString)
        XCTAssertTrue(restoreResult.isSuccess)
        let restored = repo.getAllAlarms().first
        XCTAssertEqual(restored?.alarmLabel, "Zip Test")
        XCTAssertEqual(restored?.isAlarmEnabled, false)
        XCTAssertEqual(restored?.assignedCode?.name, "Desk")
        XCTAssertEqual(storage.openForAlarm(alarmId: restored!.alarmId), Data("custom-ringtone-data".utf8))
    }

    func testPureSwiftZipBuilderAndReaderRoundTrip() throws {
        let entries: [(name: String, data: Data)] = [
            ("manifest.json", Data("{\"v\":1}".utf8)),
            ("ringtones/1", Data([0x01, 0x02, 0x03, 0x04]))
        ]
        let archive = PureSwiftZipBuilder.buildStoredZip(entries: entries)
        let extracted = try PureSwiftZipReader.extractAllEntries(from: archive)
        XCTAssertEqual(extracted.count, 2)
        XCTAssertEqual(extracted.first { $0.name == "manifest.json" }?.data, Data("{\"v\":1}".utf8))
        XCTAssertEqual(extracted.first { $0.name == "ringtones/1" }?.data, Data([0x01, 0x02, 0x03, 0x04]))
    }
}

private final class StubBackupRepository: BackupRepository {
    private let alarmsRepo: AlarmsRepository
    private let codesRepo: CodesRepository
    private var alarmIdMap: [Int64: Int64] = [:]
    private var codeIdMap: [Int64: Int64] = [:]

    init(alarmsRepo: AlarmsRepository, codesRepo: CodesRepository) {
        self.alarmsRepo = alarmsRepo
        self.codesRepo = codesRepo
    }

    func readAlarmsForBackup() -> [BackupAlarm] {
        alarmsRepo.getAllAlarms().map { alarm in
            BackupAlarm(
                alarmId: alarm.alarmId,
                alarmHourOfDay: alarm.alarmHourOfDay,
                alarmMinute: alarm.alarmMinute,
                nextAlarmTimeInMillis: alarm.nextAlarmTimeInMillis,
                repeatingAlarmDays: alarm.repeatingMode.repeatingDays?.map(\.rawValueString).joined(separator: ", "),
                numberOfSnoozes: alarm.snoozeConfig.snoozeMode.numberOfSnoozes,
                snoozeDurationInMinutes: alarm.snoozeConfig.snoozeMode.snoozeDurationInMinutes,
                ringtone: alarm.ringtone.rawValue,
                hasCustomRingtoneFile: alarm.customRingtoneUriString != nil,
                alarmVolumePercentage: 0,
                vibrationIntensityPercentage: alarm.vibrationIntensityPercentage,
                isUsingCode: alarm.isUsingCode,
                assignedCodeId: alarm.assignedCode?.codeId,
                isOpenCodeLinkEnabled: alarm.isOpenCodeLinkEnabled,
                cancelLockDurationInMinutes: alarm.cancelLockDurationInMinutes,
                isEmergencyTaskEnabled: alarm.isEmergencyTaskEnabled,
                alarmLabel: alarm.alarmLabel,
                gentleWakeUpDurationInSeconds: alarm.gentleWakeUpDurationInSeconds,
                temporaryMuteDurationInSeconds: alarm.temporaryMuteDurationInSeconds
            )
        }
    }

    func readCodesForBackup() -> [BackupCode] {
        codesRepo.getCodes().map { BackupCode(codeId: $0.codeId, value: $0.value, name: $0.name) }
    }

    func getAllAlarmIds() -> [Int64] {
        alarmsRepo.getAllAlarms().map(\.alarmId)
    }

    func replaceAll(codes: [BackupCode], alarms: [BackupAlarm]) throws -> RestoreIdMappings {
        for existing in alarmsRepo.getAllAlarms() {
            try alarmsRepo.deleteAlarm(alarmId: existing.alarmId)
        }
        var localCodeMap: [Int64: Int64] = [:]
        for code in codes {
            let newId = try codesRepo.findOrCreateCode(value: code.value)
            try codesRepo.updateCodeName(codeId: newId, name: code.name)
            localCodeMap[code.codeId] = newId
        }
        var localAlarmMap: [Int64: Int64] = [:]
        for bAlarm in alarms {
            let mappedCodeId = bAlarm.assignedCodeId.flatMap { localCodeMap[$0] }
            let codeObj = mappedCodeId.map { Code(codeId: $0, value: "restored-qr", name: "Hallway") }
            let alarm = Alarm(
                alarmId: 0,
                alarmHourOfDay: bAlarm.alarmHourOfDay,
                alarmMinute: bAlarm.alarmMinute,
                isAlarmEnabled: false,
                isAlarmRunning: false,
                repeatingMode: .once,
                nextAlarmTimeInMillis: bAlarm.nextAlarmTimeInMillis,
                snoozeConfig: Alarm.SnoozeConfig(
                    snoozeMode: Alarm.SnoozeMode(numberOfSnoozes: bAlarm.numberOfSnoozes, snoozeDurationInMinutes: bAlarm.snoozeDurationInMinutes),
                    numberOfSnoozesLeft: bAlarm.numberOfSnoozes,
                    isAlarmSnoozed: false,
                    nextSnoozedAlarmTimeInMillis: nil
                ),
                ringtone: Alarm.Ringtone(rawValue: bAlarm.ringtone) ?? .gentleGuitar,
                customRingtoneUriString: nil,
                alarmVolumeMode: .system,
                vibrationIntensityPercentage: bAlarm.vibrationIntensityPercentage,
                isUsingCode: bAlarm.isUsingCode,
                assignedCode: codeObj,
                isOpenCodeLinkEnabled: bAlarm.isOpenCodeLinkEnabled,
                cancelLockDurationInMinutes: bAlarm.cancelLockDurationInMinutes,
                isEmergencyTaskEnabled: bAlarm.isEmergencyTaskEnabled,
                alarmLabel: bAlarm.alarmLabel,
                gentleWakeUpDurationInSeconds: bAlarm.gentleWakeUpDurationInSeconds,
                temporaryMuteDurationInSeconds: bAlarm.temporaryMuteDurationInSeconds,
                skipAlarmUntilTimeInMillis: nil
            )
            let newId = try alarmsRepo.addOrEditAlarm(alarm)
            localAlarmMap[bAlarm.alarmId] = newId
        }
        self.codeIdMap = localCodeMap
        self.alarmIdMap = localAlarmMap
        return RestoreIdMappings(alarmIdMap: localAlarmMap, codeIdMap: localCodeMap)
    }
}
