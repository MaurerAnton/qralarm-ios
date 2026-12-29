// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

// MARK: - Protocol Interfaces

public protocol AlarmsRepository: AnyObject {
    func addOrEditAlarm(_ alarm: Alarm) throws -> Int64
    func setAlarmEnabled(alarmId: Int64, enabled: Bool) throws
    func setAlarmRunning(alarmId: Int64, running: Bool) throws
    func setAlarmSnoozed(alarmId: Int64, snoozed: Bool) throws
    func setSkipNextAlarm(alarmId: Int64, skip: Bool) throws
    func getAlarm(alarmId: Int64) -> Alarm?
    func getAlarmPublisher(alarmId: Int64) -> AnyPublisher<Alarm?, Never>
    func getAllAlarms() -> [Alarm]
    func getAllAlarmsPublisher() -> AnyPublisher<[Alarm], Never>
    func deleteAlarm(alarmId: Int64) throws
    func setAvailableSnoozes(alarmId: Int64, availableSnoozes: Int) throws
    func setAlarmRingtoneUri(alarmId: Int64, uri: String?) throws
    func setAlarmRingtone(alarmId: Int64, ringtone: Alarm.Ringtone) throws
}

public protocol CodesRepository: AnyObject {
    func getCodes() -> [Code]
    func getCodesPublisher() -> AnyPublisher<[Code], Never>
    func getCode(codeId: Int64) -> Code?
    func getCodePublisher(codeId: Int64) -> AnyPublisher<Code?, Never>
    func findOrCreateCode(value: String) throws -> Int64
    func updateCodeName(codeId: Int64, name: String?) throws
    func getDefaultAlarmCode() -> Code?
    func getDefaultAlarmCodePublisher() -> AnyPublisher<Code?, Never>
    func setDefaultAlarmCode(value: String?, name: String?) throws
    func setDefaultAlarmCodeById(codeId: Int64?) throws
    func cleanupUnreferencedCodes() throws
    func migrateLegacyDefaultAlarmCode() throws
}

public protocol AlarmRingtoneStorage: AnyObject {
    func saveContentUriForAlarm(contentUriString: String, alarmId: Int64) throws -> String
    func duplicateForAlarm(sourceAlarmId: Int64, newAlarmId: Int64) -> String?
    func openForAlarm(alarmId: Int64) -> Data?
    func writeForAlarm(alarmId: Int64, data: Data) -> String?
    func deleteForAlarm(alarmId: Int64)
    func exists(alarmId: Int64) -> Bool
    func migrateToDeviceProtectedStorage(alarmId: Int64) -> String?
}

public protocol AlarmScheduler: AnyObject {
    func setAlarm(alarmId: Int64, alarmTimeInMillis: Int64, isSnoozeAlarm: Bool)
    func stopRinging()
    func cancelAlarm(alarmId: Int64)
    func scheduleUpcomingAlarmNotification(alarmId: Int64, upcomingAlarmNotificationTimeInMillis: Int64)
    func cancelUpcomingAlarmNotification(alarmId: Int64)
    func canScheduleExactAlarms() -> Bool
    func canUseFullScreenIntent() -> Bool
}

public protocol AlarmNotifier: AnyObject {
    func showUpcomingAlarmNotification(
        alarmId: Int64,
        alarmHourOfDay: Int,
        alarmMinute: Int,
        isSnoozeAlarm: Bool
    )
    func notifyAboutMissedAlarm()
    func notifyAboutEmergencyDisabledRepeatingAlarm()
}

public protocol AlarmMuter: AnyObject {
    func muteTemporarily(durationInSeconds: Int)
    func muteForEmergencyTask()
}

public protocol AlarmRingingState: AnyObject {
    var isAnyAlarmRinging: Bool { get }
}

public protocol UserDataRepository: AnyObject {
    func setIntroductionFinished(finished: Bool)
    var isIntroductionFinished: Bool { get }
    var isIntroductionFinishedPublisher: AnyPublisher<Bool, Never> { get }

    func setOptimizationGuideState(state: OptimizationGuideState)
    var optimizationGuideState: OptimizationGuideState { get }
    var optimizationGuideStatePublisher: AnyPublisher<OptimizationGuideState, Never> { get }

    func setTemporaryScannedCode(code: String?)
    var temporaryScannedCode: String? { get }
    var temporaryScannedCodePublisher: AnyPublisher<String?, Never> { get }

    func setAlarmMissedDetected(detected: Bool)
    var isAlarmMissedDetected: Bool { get }
    var isAlarmMissedDetectedPublisher: AnyPublisher<Bool, Never> { get }

    func setNextRatePromptTimeInMillis(promptTime: Int64)
    var nextRatePromptTimeInMillis: Int64? { get }
    var nextRatePromptTimeInMillisPublisher: AnyPublisher<Int64?, Never> { get }

    func setEmergencySliderRange(range: ClosedRange<Int>)
    var emergencySliderRange: ClosedRange<Int> { get }
    var emergencySliderRangePublisher: AnyPublisher<ClosedRange<Int>, Never> { get }

    func setEmergencyRequiredMatches(matches: Int)
    var emergencyRequiredMatches: Int { get }
    var emergencyRequiredMatchesPublisher: AnyPublisher<Int, Never> { get }

    func setEmergencyDisableRepeatingAlarms(disable: Bool)
    var isEmergencyDisableRepeatingAlarmsEnabled: Bool { get }
    var isEmergencyDisableRepeatingAlarmsEnabledPublisher: AnyPublisher<Bool, Never> { get }

    func setTheme(theme: Theme)
    var theme: Theme { get }
    var themePublisher: AnyPublisher<Theme, Never> { get }

    func setWhatsNewLastShownVersionCode(versionCode: Int)
    var whatsNewLastShownVersionCode: Int? { get }
    var whatsNewLastShownVersionCodePublisher: AnyPublisher<Int?, Never> { get }

    func getDefaultAlarmCodeId() -> Int64?
    func setDefaultAlarmCodeId(_ id: Int64?)
    var defaultAlarmCodeIdPublisher: AnyPublisher<Int64?, Never> { get }

    func getHasMigratedDefaultAlarmCode() -> Bool
    func setHasMigratedDefaultAlarmCode(migrated: Bool)
    func getLegacyDefaultAlarmCodeValue() -> String?
    func clearLegacyDefaultAlarmCode()
}

public protocol BackupRepository: AnyObject {
    func readAlarmsForBackup() -> [BackupAlarm]
    func readCodesForBackup() -> [BackupCode]
    func getAllAlarmIds() -> [Int64]
    func replaceAll(codes: [BackupCode], alarms: [BackupAlarm]) throws -> RestoreIdMappings
}

public struct RestoreIdMappings: Equatable, Sendable {
    public let alarmIdMap: [Int64: Int64]
    public let codeIdMap: [Int64: Int64]

    public init(alarmIdMap: [Int64: Int64], codeIdMap: [Int64: Int64]) {
        self.alarmIdMap = alarmIdMap
        self.codeIdMap = codeIdMap
    }
}

public protocol BackupReader: AnyObject {
    var metadata: BackupMetadata { get }
    var bundle: BackupBundle { get }
    func openRingtone(oldAlarmId: Int64) -> Data?
    func close()
}

public protocol BackupCodec: AnyObject {
    func write(
        bundle: BackupBundle,
        destinationUriString: String,
        openRingtone: (Int64) -> Data?
    ) throws
    func open(sourceUriString: String) throws -> BackupReader
}

// MARK: - Next Alarm Occurrence Calculator

public enum GetNextAlarmOccurrence {
    /// Computes the next occurrence time for an alarm, DST-safe.
    /// - Parameters:
    ///   - onlyOnceAlarmDateInMillis: Only the date portion is used by `.once` mode.
    ///   - skipUntilTimeInMillis: Used only by `.days` mode.
    public static func invoke(
        hourOfDay: Int,
        minute: Int,
        repeatingMode: Alarm.RepeatingMode,
        onlyOnceAlarmDateInMillis: Int64,
        skipUntilTimeInMillis: Int64?,
        now: Date,
        calendar: Calendar
    ) -> Date {
        func occurrenceOn(date: Date) -> Date {
            var comps = calendar.dateComponents([.year, .month, .day], from: date)
            comps.hour = hourOfDay
            comps.minute = minute
            comps.second = 0
            comps.nanosecond = 0
            return calendar.date(from: comps) ?? date
        }

        var date: Date
        switch repeatingMode {
        case .once:
            date = calendar.startOfDay(for: Date(epochMillis: onlyOnceAlarmDateInMillis))
        case .days:
            date = calendar.startOfDay(for: now)
        }

        func isValid(_ occurrence: Date) -> Bool {
            if occurrence <= now { return false }
            switch repeatingMode {
            case .once:
                return true
            case .days(let repeatingDays):
                let weekday = calendar.component(.weekday, from: occurrence)
                guard let dayOfWeek = DayOfWeek(calendarWeekday: weekday),
                      repeatingDays.contains(dayOfWeek) else {
                    return false
                }
                if let skipUntil = skipUntilTimeInMillis {
                    return occurrence.epochMillis > skipUntil
                }
                return true
            }
        }

        var occurrence = occurrenceOn(date: date)
        // Safety bound to avoid infinite loop if repeating days is empty.
        if case .days(let days) = repeatingMode, days.isEmpty {
            return occurrence
        }
        var iterations = 0
        while !isValid(occurrence) && iterations < 3700 {
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: date) else {
                break
            }
            date = nextDay
            occurrence = occurrenceOn(date: date)
            iterations += 1
        }
        return occurrence
    }
}

// MARK: - Ringing State Implementation

public final class AlarmServiceRingingState: AlarmRingingState, @unchecked Sendable {
    private let lock = NSLock()
    private var _isAnyAlarmRinging: Bool = false

    public init() {}

    public var isAnyAlarmRinging: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isAnyAlarmRinging
    }

    public func onRingingStarted() {
        lock.lock()
        _isAnyAlarmRinging = true
        lock.unlock()
    }

    public func onRingingStopped() {
        lock.lock()
        _isAnyAlarmRinging = false
        lock.unlock()
    }
}

// MARK: - SetAlarm

public final class SetAlarm {
    public enum Result: Equatable {
        case success(alarmTimeInMillis: Int64)
        case failure
    }

    private let alarmScheduler: AlarmScheduler
    private let alarmNotifier: AlarmNotifier
    private let alarmsRepository: AlarmsRepository
    private let clock: Clock

    public init(
        alarmScheduler: AlarmScheduler,
        alarmNotifier: AlarmNotifier,
        alarmsRepository: AlarmsRepository,
        clock: Clock
    ) {
        self.alarmScheduler = alarmScheduler
        self.alarmNotifier = alarmNotifier
        self.alarmsRepository = alarmsRepository
        self.clock = clock
    }

    @discardableResult
    public func invoke(alarmId: Int64, isReschedulingMissedAlarm: Bool) -> Result {
        guard let alarm = alarmsRepository.getAlarm(alarmId: alarmId) else {
            return .failure
        }
        let currentDateTime = clock.now
        let alarmDateTime: Date
        if isReschedulingMissedAlarm {
            var comps = clock.calendar.dateComponents([.year, .month, .day], from: currentDateTime)
            comps.hour = alarm.alarmHourOfDay
            comps.minute = alarm.alarmMinute
            comps.second = 0
            comps.nanosecond = 0
            alarmDateTime = clock.calendar.date(from: comps) ?? currentDateTime
        } else {
            alarmDateTime = GetNextAlarmOccurrence.invoke(
                hourOfDay: alarm.alarmHourOfDay,
                minute: alarm.alarmMinute,
                repeatingMode: alarm.repeatingMode,
                onlyOnceAlarmDateInMillis: alarm.nextAlarmTimeInMillis,
                skipUntilTimeInMillis: alarm.skipAlarmUntilTimeInMillis,
                now: currentDateTime,
                calendar: clock.calendar
            )
        }

        let alarmTimeInMillis = alarmDateTime.epochMillis
        var updatedAlarm = alarm
        updatedAlarm.nextAlarmTimeInMillis = alarmTimeInMillis
        _ = try? alarmsRepository.addOrEditAlarm(updatedAlarm)

        alarmScheduler.cancelUpcomingAlarmNotification(alarmId: alarmId)
        alarmScheduler.setAlarm(
            alarmId: alarmId,
            alarmTimeInMillis: alarmTimeInMillis,
            isSnoozeAlarm: false
        )

        if !alarm.isAlarmEnabled {
            try? alarmsRepository.setAlarmEnabled(alarmId: alarmId, enabled: true)
        }

        if !isReschedulingMissedAlarm {
            let twoHoursBeforeAlarm = alarmDateTime.addingTimeInterval(-2 * 3600)
            if twoHoursBeforeAlarm <= currentDateTime {
                alarmNotifier.showUpcomingAlarmNotification(
                    alarmId: alarmId,
                    alarmHourOfDay: alarm.alarmHourOfDay,
                    alarmMinute: alarm.alarmMinute,
                    isSnoozeAlarm: false
                )
            } else {
                alarmScheduler.scheduleUpcomingAlarmNotification(
                    alarmId: alarmId,
                    upcomingAlarmNotificationTimeInMillis: twoHoursBeforeAlarm.epochMillis
                )
            }
        }

        return .success(alarmTimeInMillis: alarmTimeInMillis)
    }
}

// MARK: - DisableAlarm

public final class DisableAlarm {
    private let alarmScheduler: AlarmScheduler
    private let alarmsRepository: AlarmsRepository

    public init(alarmScheduler: AlarmScheduler, alarmsRepository: AlarmsRepository) {
        self.alarmScheduler = alarmScheduler
        self.alarmsRepository = alarmsRepository
    }

    public func invoke(alarmId: Int64) {
        let alarm = alarmsRepository.getAlarm(alarmId: alarmId)
        alarmScheduler.cancelAlarm(alarmId: alarmId)
        alarmScheduler.cancelUpcomingAlarmNotification(alarmId: alarmId)

        if alarm?.isAlarmEnabled == true {
            try? alarmsRepository.setAlarmEnabled(alarmId: alarmId, enabled: false)
        }
        if alarm?.snoozeConfig.isAlarmSnoozed == true {
            try? alarmsRepository.setAlarmSnoozed(alarmId: alarmId, snoozed: false)
        }
    }
}

// MARK: - SnoozeAlarm

public final class SnoozeAlarm {
    public enum Result: Equatable {
        case snoozed
        case notAvailable
    }

    private let alarmScheduler: AlarmScheduler
    private let alarmNotifier: AlarmNotifier
    private let alarmsRepository: AlarmsRepository
    private let clock: Clock

    public init(
        alarmScheduler: AlarmScheduler,
        alarmNotifier: AlarmNotifier,
        alarmsRepository: AlarmsRepository,
        clock: Clock
    ) {
        self.alarmScheduler = alarmScheduler
        self.alarmNotifier = alarmNotifier
        self.alarmsRepository = alarmsRepository
        self.clock = clock
    }

    @discardableResult
    public func invoke(alarmId: Int64, isReschedulingCurrentOrMissedSnooze: Bool) -> Result {
        guard let alarm = alarmsRepository.getAlarm(alarmId: alarmId) else {
            return .notAvailable
        }

        if !isReschedulingCurrentOrMissedSnooze && !alarm.isSnoozeAvailable {
            return .notAvailable
        }

        let snoozeAlarmTimeInMillis: Int64?
        if isReschedulingCurrentOrMissedSnooze {
            snoozeAlarmTimeInMillis = alarm.snoozeConfig.nextSnoozedAlarmTimeInMillis
        } else {
            var comps = clock.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: clock.now)
            comps.second = 0
            comps.nanosecond = 0
            let base = clock.calendar.date(from: comps) ?? clock.now
            let snoozedDate = clock.calendar.date(
                byAdding: .minute,
                value: alarm.snoozeConfig.snoozeMode.snoozeDurationInMinutes,
                to: base
            ) ?? base
            snoozeAlarmTimeInMillis = snoozedDate.epochMillis
        }

        var updated = alarm
        updated.snoozeConfig.numberOfSnoozesLeft = isReschedulingCurrentOrMissedSnooze
            ? alarm.snoozeConfig.numberOfSnoozesLeft
            : alarm.snoozeConfig.numberOfSnoozesLeft - 1
        updated.snoozeConfig.isAlarmSnoozed = true
        updated.snoozeConfig.nextSnoozedAlarmTimeInMillis = snoozeAlarmTimeInMillis
        _ = try? alarmsRepository.addOrEditAlarm(updated)

        if let snoozeTime = snoozeAlarmTimeInMillis {
            alarmScheduler.setAlarm(
                alarmId: alarm.alarmId,
                alarmTimeInMillis: snoozeTime,
                isSnoozeAlarm: true
            )

            let hm = TimeFormatting.getHourAndMinuteOfAlarmTimeInMillis(
                alarmTimeInMillis: snoozeTime,
                timeZone: clock.timeZone
            )
            alarmNotifier.showUpcomingAlarmNotification(
                alarmId: alarm.alarmId,
                alarmHourOfDay: hm.hour,
                alarmMinute: hm.minute,
                isSnoozeAlarm: true
            )
        }

        return .snoozed
    }
}

// MARK: - AdvanceAlarmToNextOccurrence

public final class AdvanceAlarmToNextOccurrence {
    private let alarmsRepository: AlarmsRepository
    private let setAlarm: SetAlarm
    private let disableAlarm: DisableAlarm

    public init(
        alarmsRepository: AlarmsRepository,
        setAlarm: SetAlarm,
        disableAlarm: DisableAlarm
    ) {
        self.alarmsRepository = alarmsRepository
        self.setAlarm = setAlarm
        self.disableAlarm = disableAlarm
    }

    public func invoke(alarmId: Int64) {
        guard let alarm = alarmsRepository.getAlarm(alarmId: alarmId) else { return }
        switch alarm.repeatingMode {
        case .once:
            disableAlarm.invoke(alarmId: alarmId)
        case .days:
            setAlarm.invoke(alarmId: alarmId, isReschedulingMissedAlarm: false)
        }
    }
}

// MARK: - DismissAlarm

public final class DismissAlarm {
    public enum Reason: Equatable {
        case stoppedWithoutCode
        case codeScanned
        case codeScannedBeforeAlarmFired
        case emergencyTaskCompleted
    }

    public enum Result: Equatable {
        case finished
        case repeatingAlarmDisabled
    }

    private let alarmsRepository: AlarmsRepository
    private let disableAlarm: DisableAlarm
    private let advanceAlarmToNextOccurrence: AdvanceAlarmToNextOccurrence
    private let userDataRepository: UserDataRepository

    public init(
        alarmsRepository: AlarmsRepository,
        disableAlarm: DisableAlarm,
        advanceAlarmToNextOccurrence: AdvanceAlarmToNextOccurrence,
        userDataRepository: UserDataRepository
    ) {
        self.alarmsRepository = alarmsRepository
        self.disableAlarm = disableAlarm
        self.advanceAlarmToNextOccurrence = advanceAlarmToNextOccurrence
        self.userDataRepository = userDataRepository
    }

    @discardableResult
    public func invoke(alarmId: Int64, reason: Reason) -> Result {
        guard let alarm = alarmsRepository.getAlarm(alarmId: alarmId) else {
            disableAlarm.invoke(alarmId: alarmId)
            return .finished
        }

        switch reason {
        case .stoppedWithoutCode, .codeScanned:
            return dismissRingingAlarm(alarm)
        case .codeScannedBeforeAlarmFired:
            return dismissBeforeAlarmFired(alarm)
        case .emergencyTaskCompleted:
            return dismissWithEmergencyTask(alarm)
        }
    }

    private func dismissRingingAlarm(_ alarm: Alarm) -> Result {
        try? alarmsRepository.setAlarmSnoozed(alarmId: alarm.alarmId, snoozed: false)
        advanceAlarmToNextOccurrence.invoke(alarmId: alarm.alarmId)
        return .finished
    }

    private func dismissBeforeAlarmFired(_ alarm: Alarm) -> Result {
        try? alarmsRepository.setAlarmSnoozed(alarmId: alarm.alarmId, snoozed: false)
        disableAlarm.invoke(alarmId: alarm.alarmId)
        try? alarmsRepository.setSkipNextAlarm(alarmId: alarm.alarmId, skip: true)
        advanceAlarmToNextOccurrence.invoke(alarmId: alarm.alarmId)
        return .finished
    }

    private func dismissWithEmergencyTask(_ alarm: Alarm) -> Result {
        let isAlarmRepeating = alarm.repeatingMode.isRepeating
        let shouldDisableRepeatingAlarms = userDataRepository.isEmergencyDisableRepeatingAlarmsEnabled

        if !isAlarmRepeating || shouldDisableRepeatingAlarms {
            disableAlarm.invoke(alarmId: alarm.alarmId)
        } else if alarm.snoozeConfig.isAlarmSnoozed {
            try? alarmsRepository.setAlarmSnoozed(alarmId: alarm.alarmId, snoozed: false)
            advanceAlarmToNextOccurrence.invoke(alarmId: alarm.alarmId)
        }

        if isAlarmRepeating && shouldDisableRepeatingAlarms {
            return .repeatingAlarmDisabled
        }
        return .finished
    }
}

// MARK: - StartAlarmRinging / StopAlarmRinging / HandleEarlyStoppedAlarm

public final class StartAlarmRinging {
    private let alarmsRepository: AlarmsRepository
    private let advanceAlarmToNextOccurrence: AdvanceAlarmToNextOccurrence

    public init(
        alarmsRepository: AlarmsRepository,
        advanceAlarmToNextOccurrence: AdvanceAlarmToNextOccurrence
    ) {
        self.alarmsRepository = alarmsRepository
        self.advanceAlarmToNextOccurrence = advanceAlarmToNextOccurrence
    }

    public func invoke(alarmId: Int64, isSnoozeAlarm: Bool?) {
        try? alarmsRepository.setAlarmRunning(alarmId: alarmId, running: true)
        guard let alarm = alarmsRepository.getAlarm(alarmId: alarmId) else { return }

        if isSnoozeAlarm == false {
            try? alarmsRepository.setAvailableSnoozes(
                alarmId: alarmId,
                availableSnoozes: alarm.snoozeConfig.snoozeMode.numberOfSnoozes
            )
        }

        try? alarmsRepository.setAlarmSnoozed(alarmId: alarmId, snoozed: false)
        advanceAlarmToNextOccurrence.invoke(alarmId: alarmId)
    }
}

public final class StopAlarmRinging {
    private let alarmsRepository: AlarmsRepository
    private let alarmScheduler: AlarmScheduler

    public init(alarmsRepository: AlarmsRepository, alarmScheduler: AlarmScheduler) {
        self.alarmsRepository = alarmsRepository
        self.alarmScheduler = alarmScheduler
    }

    public func invoke(alarmId: Int64) {
        try? alarmsRepository.setAlarmRunning(alarmId: alarmId, running: false)
        alarmScheduler.stopRinging()
    }
}

public final class HandleEarlyStoppedAlarm {
    private let alarmsRepository: AlarmsRepository
    private let advanceAlarmToNextOccurrence: AdvanceAlarmToNextOccurrence

    public init(
        alarmsRepository: AlarmsRepository,
        advanceAlarmToNextOccurrence: AdvanceAlarmToNextOccurrence
    ) {
        self.alarmsRepository = alarmsRepository
        self.advanceAlarmToNextOccurrence = advanceAlarmToNextOccurrence
    }

    public func invoke(alarmId: Int64) {
        guard let alarm = alarmsRepository.getAlarm(alarmId: alarmId) else { return }
        if alarm.snoozeConfig.isAlarmSnoozed {
            try? alarmsRepository.setAlarmSnoozed(alarmId: alarmId, snoozed: false)
        }
        advanceAlarmToNextOccurrence.invoke(alarmId: alarmId)
    }
}

// MARK: - RescheduleAlarms

public final class RescheduleAlarms {
    private let alarmsRepository: AlarmsRepository
    private let alarmScheduler: AlarmScheduler
    private let alarmNotifier: AlarmNotifier
    private let userDataRepository: UserDataRepository
    private let setAlarm: SetAlarm
    private let disableAlarm: DisableAlarm
    private let snoozeAlarm: SnoozeAlarm
    private let advanceAlarmToNextOccurrence: AdvanceAlarmToNextOccurrence
    private let clock: Clock

    public init(
        alarmsRepository: AlarmsRepository,
        alarmScheduler: AlarmScheduler,
        alarmNotifier: AlarmNotifier,
        userDataRepository: UserDataRepository,
        setAlarm: SetAlarm,
        disableAlarm: DisableAlarm,
        snoozeAlarm: SnoozeAlarm,
        advanceAlarmToNextOccurrence: AdvanceAlarmToNextOccurrence,
        clock: Clock
    ) {
        self.alarmsRepository = alarmsRepository
        self.alarmScheduler = alarmScheduler
        self.alarmNotifier = alarmNotifier
        self.userDataRepository = userDataRepository
        self.setAlarm = setAlarm
        self.disableAlarm = disableAlarm
        self.snoozeAlarm = snoozeAlarm
        self.advanceAlarmToNextOccurrence = advanceAlarmToNextOccurrence
        self.clock = clock
    }

    public func invoke(rescheduleAlarmsIfMissedByFiveMinutes: Bool = true) {
        if !alarmScheduler.canScheduleExactAlarms() {
            for alarm in alarmsRepository.getAllAlarms() {
                disableAlarm.invoke(alarmId: alarm.alarmId)
            }
            return
        }

        let fiveMinutesInMillis: Int64 = 5 * 60000
        let currentTimeInMillis = clock.millis()

        for alarm in alarmsRepository.getAllAlarms() {
            if alarm.snoozeConfig.isAlarmSnoozed,
               let snoozedAlarmTimeInMillis = alarm.snoozeConfig.nextSnoozedAlarmTimeInMillis {
                if snoozedAlarmTimeInMillis < currentTimeInMillis {
                    if rescheduleAlarmsIfMissedByFiveMinutes &&
                        snoozedAlarmTimeInMillis + fiveMinutesInMillis > currentTimeInMillis {
                        _ = snoozeAlarm.invoke(
                            alarmId: alarm.alarmId,
                            isReschedulingCurrentOrMissedSnooze: true
                        )
                    } else {
                        alarmNotifier.notifyAboutMissedAlarm()
                        userDataRepository.setAlarmMissedDetected(detected: true)
                        try? alarmsRepository.setAlarmSnoozed(alarmId: alarm.alarmId, snoozed: false)
                        advanceAlarmToNextOccurrence.invoke(alarmId: alarm.alarmId)
                    }
                } else {
                    _ = snoozeAlarm.invoke(
                        alarmId: alarm.alarmId,
                        isReschedulingCurrentOrMissedSnooze: true
                    )
                }
            } else if alarm.isAlarmEnabled {
                let alarmTimeInMillis = alarm.nextAlarmTimeInMillis
                if alarmTimeInMillis < currentTimeInMillis {
                    if rescheduleAlarmsIfMissedByFiveMinutes &&
                        alarmTimeInMillis + fiveMinutesInMillis > currentTimeInMillis {
                        _ = setAlarm.invoke(alarmId: alarm.alarmId, isReschedulingMissedAlarm: true)
                    } else {
                        alarmNotifier.notifyAboutMissedAlarm()
                        userDataRepository.setAlarmMissedDetected(detected: true)
                        advanceAlarmToNextOccurrence.invoke(alarmId: alarm.alarmId)
                    }
                } else {
                    _ = setAlarm.invoke(alarmId: alarm.alarmId, isReschedulingMissedAlarm: false)
                }
            }
        }
    }
}

// MARK: - SetNextAlarmSkipped

public final class SetNextAlarmSkipped {
    private let alarmsRepository: AlarmsRepository
    private let alarmScheduler: AlarmScheduler
    private let rescheduleAlarms: RescheduleAlarms

    public init(
        alarmsRepository: AlarmsRepository,
        alarmScheduler: AlarmScheduler,
        rescheduleAlarms: RescheduleAlarms
    ) {
        self.alarmsRepository = alarmsRepository
        self.alarmScheduler = alarmScheduler
        self.rescheduleAlarms = rescheduleAlarms
    }

    public func invoke(alarmId: Int64, skipped: Bool) {
        try? alarmsRepository.setSkipNextAlarm(alarmId: alarmId, skip: skipped)
        alarmScheduler.cancelUpcomingAlarmNotification(alarmId: alarmId)
        rescheduleAlarms.invoke()
    }
}

// MARK: - GetNextAlarm

public final class GetNextAlarm {
    public enum NextAlarm: Equatable {
        case regular(timeInMillis: Int64, alarm: Alarm)
        case snoozed(timeInMillis: Int64)

        public var timeInMillis: Int64 {
            switch self {
            case .regular(let time, _): return time
            case .snoozed(let time): return time
            }
        }
    }

    private let alarmsRepository: AlarmsRepository

    public init(alarmsRepository: AlarmsRepository) {
        self.alarmsRepository = alarmsRepository
    }

    public func invoke() -> NextAlarm? {
        let alarms = alarmsRepository.getAllAlarms()
        var candidates: [NextAlarm] = []

        // Snoozed alarms take precedence on equal timestamps (matches upstream ordering).
        for alarm in alarms {
            if alarm.snoozeConfig.isAlarmSnoozed,
               let snoozedTime = alarm.snoozeConfig.nextSnoozedAlarmTimeInMillis {
                candidates.append(.snoozed(timeInMillis: snoozedTime))
            }
        }

        for alarm in alarms where alarm.isAlarmEnabled {
            candidates.append(.regular(timeInMillis: alarm.nextAlarmTimeInMillis, alarm: alarm))
        }

        return candidates.min { lhs, rhs in
            lhs.timeInMillis < rhs.timeInMillis
        }
    }
}

// MARK: - CanManipulateAlarm

public final class CanManipulateAlarm {
    private let alarmsRepository: AlarmsRepository
    private let clock: Clock

    public init(alarmsRepository: AlarmsRepository, clock: Clock) {
        self.alarmsRepository = alarmsRepository
        self.clock = clock
    }

    public func invoke(alarmId: Int64) -> Bool {
        guard let alarm = alarmsRepository.getAlarm(alarmId: alarmId) else {
            return false
        }
        if !alarm.isUsingCode || !alarm.isAlarmEnabled || alarm.cancelLockDurationInMinutes == 0 {
            return true
        }

        let now = clock.now
        let alarmDate = Date(epochMillis: alarm.nextAlarmTimeInMillis)
        let minutesUntilAlarm = Int(floor(alarmDate.timeIntervalSince(now) / 60.0))

        return minutesUntilAlarm >= alarm.cancelLockDurationInMinutes
    }
}

// MARK: - AddOrEditAlarm

public final class AddOrEditAlarm {
    public enum Result: Equatable {
        case success(alarmId: Int64)
        case customRingtoneSaveFailed(alarmId: Int64)

        public var alarmId: Int64 {
            switch self {
            case .success(let id): return id
            case .customRingtoneSaveFailed(let id): return id
            }
        }
    }

    private let alarmsRepository: AlarmsRepository
    private let codesRepository: CodesRepository
    private let alarmRingtoneStorage: AlarmRingtoneStorage

    public init(
        alarmsRepository: AlarmsRepository,
        codesRepository: CodesRepository,
        alarmRingtoneStorage: AlarmRingtoneStorage
    ) {
        self.alarmsRepository = alarmsRepository
        self.codesRepository = codesRepository
        self.alarmRingtoneStorage = alarmRingtoneStorage
    }

    public func invoke(
        alarm: Alarm,
        temporaryCustomRingtoneContentUriString: String? = nil
    ) throws -> Result {
        var resolvedAlarm = alarm
        resolvedAlarm.assignedCode = try resolveCode(alarm.assignedCode)
        let alarmId = try alarmsRepository.addOrEditAlarm(resolvedAlarm)

        try? codesRepository.cleanupUnreferencedCodes()

        guard let tempUri = temporaryCustomRingtoneContentUriString else {
            return .success(alarmId: alarmId)
        }

        do {
            let savedUri = try alarmRingtoneStorage.saveContentUriForAlarm(
                contentUriString: tempUri,
                alarmId: alarmId
            )
            try alarmsRepository.setAlarmRingtoneUri(alarmId: alarmId, uri: savedUri)
            return .success(alarmId: alarmId)
        } catch {
            return .customRingtoneSaveFailed(alarmId: alarmId)
        }
    }

    private func resolveCode(_ code: Code?) throws -> Code? {
        guard let code else { return nil }
        let id: Int64
        if code.codeId != 0 {
            id = code.codeId
        } else {
            id = try codesRepository.findOrCreateCode(value: code.value)
        }
        let stored = codesRepository.getCode(codeId: id)
        if stored?.name != code.name {
            try? codesRepository.updateCodeName(codeId: id, name: code.name)
        }
        return Code(codeId: id, value: code.value, name: code.name)
    }
}

// MARK: - CopyAlarm

public final class CopyAlarm {
    private let alarmsRepository: AlarmsRepository
    private let alarmRingtoneStorage: AlarmRingtoneStorage

    public init(
        alarmsRepository: AlarmsRepository,
        alarmRingtoneStorage: AlarmRingtoneStorage
    ) {
        self.alarmsRepository = alarmsRepository
        self.alarmRingtoneStorage = alarmRingtoneStorage
    }

    public func invoke(alarmId: Int64) {
        guard let sourceAlarm = alarmsRepository.getAlarm(alarmId: alarmId) else { return }

        var copiedAlarm = sourceAlarm
        copiedAlarm.alarmId = 0
        copiedAlarm.isAlarmEnabled = false
        copiedAlarm.isAlarmRunning = false
        copiedAlarm.snoozeConfig.numberOfSnoozesLeft = sourceAlarm.snoozeConfig.snoozeMode.numberOfSnoozes
        copiedAlarm.snoozeConfig.isAlarmSnoozed = false
        copiedAlarm.snoozeConfig.nextSnoozedAlarmTimeInMillis = nil
        copiedAlarm.skipAlarmUntilTimeInMillis = nil

        guard let newAlarmId = try? alarmsRepository.addOrEditAlarm(copiedAlarm) else { return }

        guard sourceAlarm.customRingtoneUriString != nil else { return }

        if let duplicatedUri = alarmRingtoneStorage.duplicateForAlarm(
            sourceAlarmId: alarmId,
            newAlarmId: newAlarmId
        ) {
            try? alarmsRepository.setAlarmRingtoneUri(alarmId: newAlarmId, uri: duplicatedUri)
        } else {
            try? alarmsRepository.setAlarmRingtoneUri(alarmId: newAlarmId, uri: nil)
            try? alarmsRepository.setAlarmRingtone(alarmId: newAlarmId, ringtone: .gentleGuitar)
        }
    }
}

// MARK: - DeleteAlarm

public final class DeleteAlarm {
    private let alarmsRepository: AlarmsRepository
    private let codesRepository: CodesRepository
    private let alarmScheduler: AlarmScheduler
    private let alarmRingtoneStorage: AlarmRingtoneStorage

    public init(
        alarmsRepository: AlarmsRepository,
        codesRepository: CodesRepository,
        alarmScheduler: AlarmScheduler,
        alarmRingtoneStorage: AlarmRingtoneStorage
    ) {
        self.alarmsRepository = alarmsRepository
        self.codesRepository = codesRepository
        self.alarmScheduler = alarmScheduler
        self.alarmRingtoneStorage = alarmRingtoneStorage
    }

    public func invoke(alarmId: Int64) {
        alarmScheduler.cancelAlarm(alarmId: alarmId)
        alarmScheduler.cancelUpcomingAlarmNotification(alarmId: alarmId)
        try? alarmsRepository.deleteAlarm(alarmId: alarmId)
        alarmRingtoneStorage.deleteForAlarm(alarmId: alarmId)
        try? codesRepository.cleanupUnreferencedCodes()
    }
}

// MARK: - MigrateCustomRingtonesToDeviceProtectedStorage

public final class MigrateCustomRingtonesToDeviceProtectedStorage {
    private let alarmsRepository: AlarmsRepository
    private let alarmRingtoneStorage: AlarmRingtoneStorage

    public init(
        alarmsRepository: AlarmsRepository,
        alarmRingtoneStorage: AlarmRingtoneStorage
    ) {
        self.alarmsRepository = alarmsRepository
        self.alarmRingtoneStorage = alarmRingtoneStorage
    }

    public func invoke() {
        let alarms = alarmsRepository.getAllAlarms()
        for alarm in alarms {
            guard let currentUri = alarm.customRingtoneUriString else { continue }
            if let migratedUri = alarmRingtoneStorage.migrateToDeviceProtectedStorage(alarmId: alarm.alarmId),
               migratedUri != currentUri {
                try? alarmsRepository.setAlarmRingtoneUri(alarmId: alarm.alarmId, uri: migratedUri)
            }
        }
    }
}

// MARK: - ResetUnavailableEmergencyRequiredMatches & ShouldShowWhatsNew

public final class ResetUnavailableEmergencyRequiredMatches {
    private let userDataRepository: UserDataRepository

    public init(userDataRepository: UserDataRepository) {
        self.userDataRepository = userDataRepository
    }

    public func invoke() {
        let requiredMatches = userDataRepository.emergencyRequiredMatches
        if !AlarmConstants.emergencyAvailableRequiredMatches.contains(requiredMatches) {
            userDataRepository.setEmergencyRequiredMatches(
                matches: AlarmConstants.emergencyDefaultRequiredMatches
            )
        }
    }
}

public final class ShouldShowWhatsNew {
    private let userDataRepository: UserDataRepository

    public init(userDataRepository: UserDataRepository) {
        self.userDataRepository = userDataRepository
    }

    public func invoke() -> Bool {
        let isIntroductionFinished = userDataRepository.isIntroductionFinished
        let lastShownVersionCode = userDataRepository.whatsNewLastShownVersionCode
        return isIntroductionFinished && lastShownVersionCode != AlarmConstants.whatsNewVersionCode
    }
}

// MARK: - Alarm Delivery Validator

public final class AlarmDeliveryValidator {
    public enum Verdict: Equatable, Sendable {
        case ring(waitMillis: Int64)
        case stopEarly
    }

    public static let abnormalLaunchToleranceMs: Int64 = 10 * 60 * 1000
    public static let earlyLaunchToleranceMs: Int64 = 5 * 1000

    private let clock: Clock

    public init(clock: Clock) {
        self.clock = clock
    }

    public func validate(alarm: Alarm?, isSnoozeAlarm: Bool?) -> Verdict {
        guard let alarm else { return .stopEarly }

        let scheduledTimeInMillis: Int64?
        if isSnoozeAlarm == true {
            scheduledTimeInMillis = alarm.snoozeConfig.nextSnoozedAlarmTimeInMillis
        } else {
            scheduledTimeInMillis = alarm.nextAlarmTimeInMillis
        }

        guard let scheduled = scheduledTimeInMillis else {
            return .ring(waitMillis: 0)
        }

        let launchDelayInMillis = clock.millis() - scheduled
        let lowerBound = -Self.earlyLaunchToleranceMs
        let upperBound = Self.abnormalLaunchToleranceMs
        if launchDelayInMillis < lowerBound || launchDelayInMillis > upperBound {
            return .stopEarly
        }

        let waitMillis = max(-launchDelayInMillis, 0)
        return .ring(waitMillis: waitMillis)
    }
}

// MARK: - Volume Calculation & Mute Controller

public final class AlarmVolumeController {
    public var onApplyVolume: ((Float) -> Void)?
    private var originalVolume: Float?

    public init() {}

    public func start(alarm: Alarm) {
        if case .custom(let percentage) = alarm.alarmVolumeMode {
            applyCustomVolume(volumePercentage: percentage)
        }
    }

    public func stop() {
        if let original = originalVolume {
            onApplyVolume?(original)
        }
        originalVolume = nil
    }

    private func applyCustomVolume(volumePercentage: Int) {
        // On iOS, track original volume in normalized [0,1] range.
        if originalVolume == nil {
            originalVolume = 0.7
        }
        onApplyVolume?(Float(max(1, min(100, volumePercentage))) / 100.0)
    }

    public static func customVolumeLevel(
        minVolume: Int,
        maxVolume: Int,
        volumePercentage: Int
    ) -> Int {
        let volumeRange = maxVolume - minVolume
        let raw = minVolume + Int(Double(volumeRange) * (Double(volumePercentage) / 100.0))
        return max(raw, minVolume + 1)
    }
}

public final class AlarmMuteController: AlarmMuter {
    public enum MuteRequest: Equatable, Sendable {
        case temporary(durationSeconds: Int)
        case emergencyTask

        public var durationSeconds: Int {
            switch self {
            case .temporary(let seconds):
                return seconds
            case .emergencyTask:
                return AlarmConstants.emergencyTaskAlarmMuteDurationInSeconds
            }
        }
    }

    private struct Session {
        var stopRinging: () -> Void
        var resumeRinging: () -> Void
        var resumeWorkItem: DispatchWorkItem?
        var hasBeenTemporarilyMuted: Bool = false
    }

    private var session: Session?
    private let lock = NSLock()
    private let defaultTemporaryDurationSeconds = 15

    public init() {}

    public func start(stopRinging: @escaping () -> Void, resumeRinging: @escaping () -> Void) {
        lock.lock()
        session = Session(
            stopRinging: stopRinging,
            resumeRinging: resumeRinging,
            resumeWorkItem: nil,
            hasBeenTemporarilyMuted: false
        )
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        session?.resumeWorkItem?.cancel()
        session = nil
        lock.unlock()
    }

    public func muteTemporarily(durationInSeconds: Int) {
        mute(.temporary(durationSeconds: durationInSeconds))
    }

    public func muteForEmergencyTask() {
        mute(.emergencyTask)
    }

    public func mute(_ request: MuteRequest) {
        lock.lock()
        guard var currentSession = session else {
            lock.unlock()
            return
        }

        if case .temporary = request {
            if currentSession.hasBeenTemporarilyMuted {
                lock.unlock()
                return
            }
            currentSession.hasBeenTemporarilyMuted = true
            session = currentSession
        }

        currentSession.resumeWorkItem?.cancel()
        let stopAction = currentSession.stopRinging
        let resumeAction = currentSession.resumeRinging
        let duration = request.durationSeconds

        let workItem = DispatchWorkItem { [weak self] in
            self?.lock.lock()
            let active = self?.session != nil
            self?.lock.unlock()
            if active {
                resumeAction()
            }
        }
        currentSession.resumeWorkItem = workItem
        session = currentSession
        lock.unlock()

        stopAction()
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(duration), execute: workItem)
    }

    public func mute(
        request: MuteRequest,
        scheduler: @escaping (Int, @escaping () -> Void) -> Void
    ) {
        lock.lock()
        guard var currentSession = session else {
            lock.unlock()
            return
        }

        if case .temporary = request {
            if currentSession.hasBeenTemporarilyMuted {
                lock.unlock()
                return
            }
            currentSession.hasBeenTemporarilyMuted = true
            session = currentSession
        }

        let stopAction = currentSession.stopRinging
        let resumeAction = currentSession.resumeRinging
        let duration = request.durationSeconds
        session = currentSession
        lock.unlock()

        stopAction()
        scheduler(duration) { [weak self] in
            self?.lock.lock()
            let active = self?.session != nil
            self?.lock.unlock()
            if active {
                resumeAction()
            }
        }
    }

    public func clearScheduledResume() {
        lock.lock()
        session?.resumeWorkItem?.cancel()
        session?.resumeWorkItem = nil
        lock.unlock()
    }
}
