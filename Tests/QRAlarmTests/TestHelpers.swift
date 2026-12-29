// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import XCTest
@testable import QRAlarmCore

// MARK: - Clock & Date Test Helpers

enum TestTime {
    static let utc = TimeZone(secondsFromGMT: 0)!
    static let berlin = TimeZone(identifier: "Europe/Berlin")!

    static func makeCalendar(_ timeZone: TimeZone = utc) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }

    static func date(
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0,
        timeZone: TimeZone = utc
    ) -> Date {
        let cal = makeCalendar(timeZone)
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = second
        comps.timeZone = timeZone
        return cal.date(from: comps)!
    }

    static func millis(
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0,
        timeZone: TimeZone = utc
    ) -> Int64 {
        date(year: year, month: month, day: day, hour: hour, minute: minute, second: second, timeZone: timeZone).epochMillis
    }
}

// MARK: - Alarm Fixtures

func makeTestAlarm(
    alarmId: Int64 = 0,
    hour: Int = 7,
    minute: Int = 30,
    isEnabled: Bool = true,
    isRunning: Bool = false,
    repeatingMode: Alarm.RepeatingMode = .once,
    nextAlarmTimeInMillis: Int64 = TestTime.millis(year: 2026, month: 10, day: 17, hour: 7, minute: 30),
    numberOfSnoozes: Int = 3,
    snoozeDurationInMinutes: Int = 10,
    numberOfSnoozesLeft: Int = 3,
    isAlarmSnoozed: Bool = false,
    nextSnoozedAlarmTimeInMillis: Int64? = nil,
    ringtone: Alarm.Ringtone = .gentleGuitar,
    customRingtoneUriString: String? = nil,
    alarmVolumeMode: Alarm.AlarmVolumeMode = .system,
    vibrationIntensityPercentage: Int = 100,
    isUsingCode: Bool = true,
    assignedCode: Code? = nil,
    isOpenCodeLinkEnabled: Bool = false,
    cancelLockDurationInMinutes: Int = 60,
    isEmergencyTaskEnabled: Bool = true,
    alarmLabel: String? = nil,
    gentleWakeUpDurationInSeconds: Int = 10,
    temporaryMuteDurationInSeconds: Int = 0,
    skipAlarmUntilTimeInMillis: Int64? = nil
) -> Alarm {
    Alarm(
        alarmId: alarmId,
        alarmHourOfDay: hour,
        alarmMinute: minute,
        isAlarmEnabled: isEnabled,
        isAlarmRunning: isRunning,
        repeatingMode: repeatingMode,
        nextAlarmTimeInMillis: nextAlarmTimeInMillis,
        snoozeConfig: Alarm.SnoozeConfig(
            snoozeMode: Alarm.SnoozeMode(
                numberOfSnoozes: numberOfSnoozes,
                snoozeDurationInMinutes: snoozeDurationInMinutes
            ),
            numberOfSnoozesLeft: numberOfSnoozesLeft,
            isAlarmSnoozed: isAlarmSnoozed,
            nextSnoozedAlarmTimeInMillis: nextSnoozedAlarmTimeInMillis
        ),
        ringtone: ringtone,
        customRingtoneUriString: customRingtoneUriString,
        alarmVolumeMode: alarmVolumeMode,
        vibrationIntensityPercentage: vibrationIntensityPercentage,
        isUsingCode: isUsingCode,
        assignedCode: assignedCode,
        isOpenCodeLinkEnabled: isOpenCodeLinkEnabled,
        cancelLockDurationInMinutes: cancelLockDurationInMinutes,
        isEmergencyTaskEnabled: isEmergencyTaskEnabled,
        alarmLabel: alarmLabel,
        gentleWakeUpDurationInSeconds: gentleWakeUpDurationInSeconds,
        temporaryMuteDurationInSeconds: temporaryMuteDurationInSeconds,
        skipAlarmUntilTimeInMillis: skipAlarmUntilTimeInMillis
    )
}

// MARK: - Test Doubles

final class FakeAlarmsRepository: AlarmsRepository {
    private var alarms: [Int64: Alarm] = [:]
    private var nextId: Int64 = 1
    private let publisher = ObservableBox<[Alarm]>([])
    var addOrEditCount = 0
    var deleteCount = 0

    func addOrEditAlarm(_ alarm: Alarm) throws -> Int64 {
        addOrEditCount += 1
        var stored = alarm
        if stored.alarmId == 0 {
            stored.alarmId = nextId
            nextId += 1
        } else if stored.alarmId >= nextId {
            nextId = stored.alarmId + 1
        }
        alarms[stored.alarmId] = stored
        notify()
        return stored.alarmId
    }

    func setAlarmEnabled(alarmId: Int64, enabled: Bool) throws {
        alarms[alarmId]?.isAlarmEnabled = enabled
        notify()
    }

    func setAlarmRunning(alarmId: Int64, running: Bool) throws {
        alarms[alarmId]?.isAlarmRunning = running
        notify()
    }

    func setAlarmSnoozed(alarmId: Int64, snoozed: Bool) throws {
        alarms[alarmId]?.snoozeConfig.isAlarmSnoozed = snoozed
        if !snoozed {
            alarms[alarmId]?.snoozeConfig.nextSnoozedAlarmTimeInMillis = nil
        }
        notify()
    }

    func setSkipNextAlarm(alarmId: Int64, skip: Bool) throws {
        if skip {
            alarms[alarmId]?.skipAlarmUntilTimeInMillis = alarms[alarmId]?.nextAlarmTimeInMillis
        } else {
            alarms[alarmId]?.skipAlarmUntilTimeInMillis = nil
        }
        notify()
    }

    func getAlarm(alarmId: Int64) -> Alarm? {
        alarms[alarmId]
    }

    func getAlarmPublisher(alarmId: Int64) -> AnyPublisher<Alarm?, Never> {
        getAllAlarmsPublisher().map { $0.first { $0.alarmId == alarmId } }.eraseToAnyPublisher()
    }

    func getAllAlarms() -> [Alarm] {
        alarms.values.sorted { $0.alarmId < $1.alarmId }
    }

    func getAllAlarmsPublisher() -> AnyPublisher<[Alarm], Never> {
        publisher.publisher
    }

    func deleteAlarm(alarmId: Int64) throws {
        deleteCount += 1
        alarms.removeValue(forKey: alarmId)
        notify()
    }

    func setAvailableSnoozes(alarmId: Int64, availableSnoozes: Int) throws {
        alarms[alarmId]?.snoozeConfig.numberOfSnoozesLeft = availableSnoozes
        notify()
    }

    func setAlarmRingtoneUri(alarmId: Int64, uri: String?) throws {
        alarms[alarmId]?.customRingtoneUriString = uri
        notify()
    }

    func setAlarmRingtone(alarmId: Int64, ringtone: Alarm.Ringtone) throws {
        alarms[alarmId]?.ringtone = ringtone
        notify()
    }

    private func notify() {
        publisher.value = alarms.values.sorted { $0.alarmId < $1.alarmId }
    }
}

final class FakeCodesRepository: CodesRepository {
    private var codes: [Int64: Code] = [:]
    private var nextId: Int64 = 1
    var defaultCodeId: Int64?
    private var legacyValue: String?
    private var hasMigrated = false
    var updateCodeNameCalls: [(Int64, String?)] = []
    var cleanupCount = 0
    var findOrCreateCount = 0
    private let publisher = ObservableBox<[Code]>([])
    private let defaultPublisher = ObservableBox<Code?>(nil)

    func getCodes() -> [Code] {
        codes.values.sorted { $0.codeId < $1.codeId }
    }

    func getCodesPublisher() -> AnyPublisher<[Code], Never> {
        publisher.publisher
    }

    func getCode(codeId: Int64) -> Code? {
        codes[codeId]
    }

    func getCodePublisher(codeId: Int64) -> AnyPublisher<Code?, Never> {
        publisher.publisher.map { $0.first { $0.codeId == codeId } }.eraseToAnyPublisher()
    }

    func findOrCreateCode(value: String) throws -> Int64 {
        findOrCreateCount += 1
        if let existing = codes.values.first(where: { $0.value == value }) {
            return existing.codeId
        }
        let id = nextId
        nextId += 1
        codes[id] = Code(codeId: id, value: value, name: nil)
        notify()
        return id
    }

    func updateCodeName(codeId: Int64, name: String?) throws {
        updateCodeNameCalls.append((codeId, name))
        codes[codeId]?.name = name
        notify()
    }

    func getDefaultAlarmCode() -> Code? {
        guard let id = defaultCodeId else { return nil }
        return codes[id]
    }

    func getDefaultAlarmCodePublisher() -> AnyPublisher<Code?, Never> {
        defaultPublisher.publisher
    }

    func setDefaultAlarmCode(value: String?, name: String?) throws {
        if let value {
            let id = try findOrCreateCode(value: value)
            if let name { try updateCodeName(codeId: id, name: name) }
            defaultCodeId = id
        } else {
            defaultCodeId = nil
        }
        try cleanupUnreferencedCodes()
        notifyDefault()
    }

    func setDefaultAlarmCodeById(codeId: Int64?) throws {
        defaultCodeId = codeId
        try cleanupUnreferencedCodes()
        notifyDefault()
    }

    func cleanupUnreferencedCodes() throws {
        cleanupCount += 1
    }

    func migrateLegacyDefaultAlarmCode() throws {
        if hasMigrated { return }
        if let legacyValue {
            let id = try findOrCreateCode(value: legacyValue)
            defaultCodeId = id
            legacyValue = nil
        }
        hasMigrated = true
    }

    func seedCode(_ code: Code) {
        codes[code.codeId] = code
        if code.codeId >= nextId { nextId = code.codeId + 1 }
        notify()
    }

    private func notify() {
        publisher.value = codes.values.sorted { $0.codeId < $1.codeId }
        notifyDefault()
    }

    private func notifyDefault() {
        defaultPublisher.value = defaultCodeId.flatMap { codes[$0] }
    }
}

final class FakeAlarmRingtoneStorage: AlarmRingtoneStorage {
    private var files: [Int64: Data] = [:]
    var saveThrowError: Error?
    var duplicateShouldSucceed: Bool = false
    var migrateResult: String?
    var deleteCalls: [Int64] = []
    var saveCalls: [(String, Int64)] = []
    var duplicateCalls: [(Int64, Int64)] = []

    func saveContentUriForAlarm(contentUriString: String, alarmId: Int64) throws -> String {
        saveCalls.append((contentUriString, alarmId))
        if let saveThrowError { throw saveThrowError }
        files[alarmId] = Data(contentUriString.utf8)
        return "file:///ringtones/\(alarmId)"
    }

    func duplicateForAlarm(sourceAlarmId: Int64, newAlarmId: Int64) -> String? {
        duplicateCalls.append((sourceAlarmId, newAlarmId))
        if !duplicateShouldSucceed { return nil }
        if let data = files[sourceAlarmId] {
            files[newAlarmId] = data
        }
        return "file:///ringtones/\(newAlarmId)"
    }

    func openForAlarm(alarmId: Int64) -> Data? {
        files[alarmId]
    }

    func writeForAlarm(alarmId: Int64, data: Data) -> String? {
        files[alarmId] = data
        return "file:///ringtones/\(alarmId)"
    }

    func deleteForAlarm(alarmId: Int64) {
        deleteCalls.append(alarmId)
        files.removeValue(forKey: alarmId)
    }

    func exists(alarmId: Int64) -> Bool {
        files[alarmId] != nil
    }

    func migrateToDeviceProtectedStorage(alarmId: Int64) -> String? {
        migrateResult
    }
}

final class FakeAlarmRingtonePlayer: AlarmRingtonePlayer {
    var isVibrationIntensitySupported: Bool = true
    var systemDefaultAvailable: Bool = true
    var playedRingtones: [(Alarm.Ringtone, Int)] = []
    var playedUris: [(String, Int)] = []
    var previewedRingtones: [Alarm.Ringtone] = []
    var previewedUris: [String] = []
    var vibrationStarted: [(Int, Int)] = []
    var vibrationOnce: [Int] = []
    var stopCount = 0
    var destroyCount = 0
    var pendingPreviewCompletion: ((Bool) -> Void)?

    func isSystemDefaultAlarmRingtoneAvailable() -> Bool {
        systemDefaultAvailable
    }

    func playAlarmRingtone(ringtone: Alarm.Ringtone, volumeIncreaseSeconds: Int) {
        playedRingtones.append((ringtone, volumeIncreaseSeconds))
    }

    func playAlarmRingtone(alarmRingtoneUri: String, volumeIncreaseSeconds: Int) {
        playedUris.append((alarmRingtoneUri, volumeIncreaseSeconds))
    }

    func playAlarmRingtonePreview(ringtone: Alarm.Ringtone, onPreviewCompleted: @escaping (Bool) -> Void) {
        previewedRingtones.append(ringtone)
        pendingPreviewCompletion = onPreviewCompleted
    }

    func playAlarmRingtonePreview(alarmRingtoneUri: String, onPreviewCompleted: @escaping (Bool) -> Void) {
        previewedUris.append(alarmRingtoneUri)
        pendingPreviewCompletion = onPreviewCompleted
    }

    func startVibration(intensityPercentage: Int, delaySeconds: Int) {
        vibrationStarted.append((intensityPercentage, delaySeconds))
    }

    func vibrateOnce(intensityPercentage: Int) {
        vibrationOnce.append(intensityPercentage)
    }

    func stop() {
        stopCount += 1
    }

    func onDestroy() {
        destroyCount += 1
    }
}

final class FakeUserDataRepository: UserDataRepository {
    var introFinished = false
    var introPub = ObservableBox(false)

    var optGuideState: OptimizationGuideState = .none
    var optGuidePub = ObservableBox<OptimizationGuideState>(.none)

    var scannedCode: String?
    var scannedCodePub = ObservableBox<String?>(nil)

    var missedDetected = false
    var missedPub = ObservableBox(false)

    var ratePrompt: Int64?
    var ratePub = ObservableBox<Int64?>(nil)

    var sliderRange: ClosedRange<Int> = 0...100
    var sliderPub = ObservableBox<ClosedRange<Int>>(0...100)

    var requiredMatches: Int = 50
    var requiredMatchesPub = ObservableBox(50)

    var disableRepeating: Bool = true
    var disableRepeatingPub = ObservableBox(true)

    var themeValue: Theme = .default
    var themePub = ObservableBox<Theme>(.default)

    var whatsNewVersion: Int?
    var whatsNewPub = ObservableBox<Int?>(nil)

    var defaultAlarmCodeIdValue: Int64?
    var defaultAlarmCodeIdPub = ObservableBox<Int64?>(nil)

    var hasMigratedDefaultCode = false
    var legacyCode: String?

    func setIntroductionFinished(finished: Bool) {
        introFinished = finished
        introPub.value = finished
    }
    var isIntroductionFinished: Bool { introFinished }
    var isIntroductionFinishedPublisher: AnyPublisher<Bool, Never> { introPub.publisher }

    func setOptimizationGuideState(state: OptimizationGuideState) {
        optGuideState = state
        optGuidePub.value = state
    }
    var optimizationGuideState: OptimizationGuideState { optGuideState }
    var optimizationGuideStatePublisher: AnyPublisher<OptimizationGuideState, Never> { optGuidePub.publisher }

    func setTemporaryScannedCode(code: String?) {
        scannedCode = code
        scannedCodePub.value = code
    }
    var temporaryScannedCode: String? { scannedCode }
    var temporaryScannedCodePublisher: AnyPublisher<String?, Never> { scannedCodePub.publisher }

    func setAlarmMissedDetected(detected: Bool) {
        missedDetected = detected
        missedPub.value = detected
    }
    var isAlarmMissedDetected: Bool { missedDetected }
    var isAlarmMissedDetectedPublisher: AnyPublisher<Bool, Never> { missedPub.publisher }

    func setNextRatePromptTimeInMillis(promptTime: Int64) {
        ratePrompt = promptTime
        ratePub.value = promptTime
    }
    var nextRatePromptTimeInMillis: Int64? { ratePrompt }
    var nextRatePromptTimeInMillisPublisher: AnyPublisher<Int64?, Never> { ratePub.publisher }

    func setEmergencySliderRange(range: ClosedRange<Int>) {
        sliderRange = range
        sliderPub.value = range
    }
    var emergencySliderRange: ClosedRange<Int> { sliderRange }
    var emergencySliderRangePublisher: AnyPublisher<ClosedRange<Int>, Never> { sliderPub.publisher }

    func setEmergencyRequiredMatches(matches: Int) {
        requiredMatches = matches
        requiredMatchesPub.value = matches
    }
    var emergencyRequiredMatches: Int { requiredMatches }
    var emergencyRequiredMatchesPublisher: AnyPublisher<Int, Never> { requiredMatchesPub.publisher }

    func setEmergencyDisableRepeatingAlarms(disable: Bool) {
        disableRepeating = disable
        disableRepeatingPub.value = disable
    }
    var isEmergencyDisableRepeatingAlarmsEnabled: Bool { disableRepeating }
    var isEmergencyDisableRepeatingAlarmsEnabledPublisher: AnyPublisher<Bool, Never> { disableRepeatingPub.publisher }

    func setTheme(theme: Theme) {
        themeValue = theme
        themePub.value = theme
    }
    var theme: Theme { themeValue }
    var themePublisher: AnyPublisher<Theme, Never> { themePub.publisher }

    func setWhatsNewLastShownVersionCode(versionCode: Int) {
        whatsNewVersion = versionCode
        whatsNewPub.value = versionCode
    }
    var whatsNewLastShownVersionCode: Int? { whatsNewVersion }
    var whatsNewLastShownVersionCodePublisher: AnyPublisher<Int?, Never> { whatsNewPub.publisher }

    func getDefaultAlarmCodeId() -> Int64? { defaultAlarmCodeIdValue }
    func setDefaultAlarmCodeId(_ id: Int64?) {
        defaultAlarmCodeIdValue = id
        defaultAlarmCodeIdPub.value = id
    }
    var defaultAlarmCodeIdPublisher: AnyPublisher<Int64?, Never> { defaultAlarmCodeIdPub.publisher }

    func getHasMigratedDefaultAlarmCode() -> Bool { hasMigratedDefaultCode }
    func setHasMigratedDefaultAlarmCode(migrated: Bool) { hasMigratedDefaultCode = migrated }
    func getLegacyDefaultAlarmCodeValue() -> String? { legacyCode }
    func clearLegacyDefaultAlarmCode() { legacyCode = nil }
}

final class FakeBackupCodec: BackupCodec {
    var writtenBundles: [BackupBundle] = []
    var writeError: Error?
    var openError: Error?
    var nextReader: StubBackupReader?

    func write(bundle: BackupBundle, destinationUriString: String, openRingtone: (Int64) -> Data?) throws {
        if let writeError { throw writeError }
        writtenBundles.append(bundle)
    }

    func open(sourceUriString: String) throws -> BackupReader {
        if let openError { throw openError }
        if let nextReader { return nextReader }
        return StubBackupReader(
            metadata: BackupMetadata(createdAtEpochMillis: 0, applicationId: "com.maureranton.qralarm", versionCode: 99, versionName: "2.11.10"),
            bundle: BackupBundle(alarms: [], codes: [], preferences: BackupPreferences())
        )
    }
}

final class StubBackupReader: BackupReader {
    let metadata: BackupMetadata
    let bundle: BackupBundle
    var ringtoneData: [Int64: Data] = [:]
    var closed = false

    init(metadata: BackupMetadata, bundle: BackupBundle) {
        self.metadata = metadata
        self.bundle = bundle
    }

    func openRingtone(oldAlarmId: Int64) -> Data? {
        ringtoneData[oldAlarmId]
    }

    func close() {
        closed = true
    }
}
