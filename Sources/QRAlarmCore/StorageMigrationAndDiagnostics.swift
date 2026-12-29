// SPDX-License-Identifier: GPL-3.0-only
import Foundation

// MARK: - Storage Migration & Diagnostics Engine (Mirrors core/storage/* & Legacy Migrations)

public struct StorageDiagnosticsReport: Equatable, Sendable {
    public let databasePath: String
    public let totalAlarms: Int
    public let enabledAlarms: Int
    public let runningAlarms: Int
    public let snoozedAlarms: Int
    public let totalCodes: Int
    public let defaultCodeId: Int64?
    public let orphanedRingtoneAlarmIds: [Int64]
    public let integrityPassed: Bool
    public let integrityMessage: String

    public init(
        databasePath: String,
        totalAlarms: Int,
        enabledAlarms: Int,
        runningAlarms: Int,
        snoozedAlarms: Int,
        totalCodes: Int,
        defaultCodeId: Int64?,
        orphanedRingtoneAlarmIds: [Int64],
        integrityPassed: Bool,
        integrityMessage: String
    ) {
        self.databasePath = databasePath
        self.totalAlarms = totalAlarms
        self.enabledAlarms = enabledAlarms
        self.runningAlarms = runningAlarms
        self.snoozedAlarms = snoozedAlarms
        self.totalCodes = totalCodes
        self.defaultCodeId = defaultCodeId
        self.orphanedRingtoneAlarmIds = orphanedRingtoneAlarmIds
        self.integrityPassed = integrityPassed
        self.integrityMessage = integrityMessage
    }
}

public final class StorageDiagnosticsEngine {
    private let database: QRAlarmDatabase
    private let alarmsRepository: AlarmsRepository
    private let codesRepository: CodesRepository
    private let userDataRepository: UserDataRepository

    public init(
        database: QRAlarmDatabase,
        alarmsRepository: AlarmsRepository,
        codesRepository: CodesRepository,
        userDataRepository: UserDataRepository
    ) {
        self.database = database
        self.alarmsRepository = alarmsRepository
        self.codesRepository = codesRepository
        self.userDataRepository = userDataRepository
    }

    public func runDiagnostics() -> StorageDiagnosticsReport {
        let alarms = alarmsRepository.getAllAlarms()
        let codes = codesRepository.getCodes()
        let defaultCodeId = userDataRepository.getDefaultAlarmCodeId()

        let integrityRows = (try? database.query("PRAGMA integrity_check", map: { $0.columnText(0) })) ?? []
        let integrityMsg = integrityRows.first ?? "unknown"
        let integrityPassed = integrityMsg.lowercased() == "ok"

        var referencedCodeIds = Set<Int64>()
        for alarm in alarms {
            if let codeId = alarm.assignedCode?.codeId {
                referencedCodeIds.insert(codeId)
            }
        }

        let validCodeIds = Set(codes.map(\.codeId))
        let orphanedAlarmIds = alarms.compactMap { alarm -> Int64? in
            guard let codeId = alarm.assignedCode?.codeId else { return nil }
            return validCodeIds.contains(codeId) ? nil : alarm.alarmId
        }

        return StorageDiagnosticsReport(
            databasePath: database.path,
            totalAlarms: alarms.count,
            enabledAlarms: alarms.filter(\.isAlarmEnabled).count,
            runningAlarms: alarms.filter(\.isAlarmRunning).count,
            snoozedAlarms: alarms.filter { $0.snoozeConfig.isAlarmSnoozed }.count,
            totalCodes: codes.count,
            defaultCodeId: defaultCodeId,
            orphanedRingtoneAlarmIds: orphanedAlarmIds,
            integrityPassed: integrityPassed,
            integrityMessage: integrityMsg
        )
    }

    public func repairOrphanedReferences() -> Int {
        var repairedCount = 0
        let codes = codesRepository.getCodes()
        let validCodeIds = Set(codes.map(\.codeId))

        for var alarm in alarmsRepository.getAllAlarms() {
            if let code = alarm.assignedCode, !validCodeIds.contains(code.codeId) {
                alarm.assignedCode = nil
                _ = try? alarmsRepository.addOrEditAlarm(alarm)
                repairedCount += 1
            }
        }
        try? codesRepository.cleanupUnreferencedCodes()
        return repairedCount
    }

    public func exportHumanReadableSummary() -> String {
        let report = runDiagnostics()
        var lines: [String] = []
        lines.append("QRAlarm Storage Diagnostics")
        lines.append("Database: \(report.databasePath)")
        lines.append("Integrity: \(report.integrityPassed ? "OK" : "FAILED") (\(report.integrityMessage))")
        lines.append("Alarms total: \(report.totalAlarms)")
        lines.append("Alarms enabled: \(report.enabledAlarms)")
        lines.append("Alarms running: \(report.runningAlarms)")
        lines.append("Alarms snoozed: \(report.snoozedAlarms)")
        lines.append("Codes total: \(report.totalCodes)")
        lines.append("Default code ID: \(report.defaultCodeId.map(String.init) ?? "none")")
        lines.append("Orphaned alarm references: \(report.orphanedRingtoneAlarmIds.count)")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Alarm Validation & Normalization Rules

public enum AlarmValidationError: Error, Equatable, Sendable {
    case hourOutOfRange(Int)
    case minuteOutOfRange(Int)
    case negativeSnoozeCount(Int)
    case negativeSnoozeDuration(Int)
    case vibrationOutOfRange(Int)
    case gentlWakeUpNegative(Int)
    case temporaryMuteNegative(Int)
    case cancelLockNegative(Int)
    case emptyRepeatingDays
}

public enum AlarmValidator {
    public static func validate(alarm: Alarm) -> [AlarmValidationError] {
        var errors: [AlarmValidationError] = []
        if !(0...23).contains(alarm.alarmHourOfDay) {
            errors.append(.hourOutOfRange(alarm.alarmHourOfDay))
        }
        if !(0...59).contains(alarm.alarmMinute) {
            errors.append(.minuteOutOfRange(alarm.alarmMinute))
        }
        if alarm.snoozeConfig.snoozeMode.numberOfSnoozes < 0 {
            errors.append(.negativeSnoozeCount(alarm.snoozeConfig.snoozeMode.numberOfSnoozes))
        }
        if alarm.snoozeConfig.snoozeMode.snoozeDurationInMinutes < 0 {
            errors.append(.negativeSnoozeDuration(alarm.snoozeConfig.snoozeMode.snoozeDurationInMinutes))
        }
        if !(0...100).contains(alarm.vibrationIntensityPercentage) {
            errors.append(.vibrationOutOfRange(alarm.vibrationIntensityPercentage))
        }
        if alarm.gentleWakeUpDurationInSeconds < 0 {
            errors.append(.gentlWakeUpNegative(alarm.gentleWakeUpDurationInSeconds))
        }
        if alarm.temporaryMuteDurationInSeconds < 0 {
            errors.append(.temporaryMuteNegative(alarm.temporaryMuteDurationInSeconds))
        }
        if alarm.cancelLockDurationInMinutes < 0 {
            errors.append(.cancelLockNegative(alarm.cancelLockDurationInMinutes))
        }
        if case .days(let days) = alarm.repeatingMode, days.isEmpty {
            errors.append(.emptyRepeatingDays)
        }
        return errors
    }

    public static func normalized(_ alarm: Alarm) -> Alarm {
        var result = alarm
        result.alarmHourOfDay = max(0, min(23, alarm.alarmHourOfDay))
        result.alarmMinute = max(0, min(59, alarm.alarmMinute))
        result.vibrationIntensityPercentage = max(0, min(100, alarm.vibrationIntensityPercentage))
        result.gentleWakeUpDurationInSeconds = max(0, alarm.gentleWakeUpDurationInSeconds)
        result.temporaryMuteDurationInSeconds = max(0, alarm.temporaryMuteDurationInSeconds)
        result.cancelLockDurationInMinutes = max(0, alarm.cancelLockDurationInMinutes)
        result.snoozeConfig.numberOfSnoozesLeft = max(0, alarm.snoozeConfig.numberOfSnoozesLeft)
        if case .custom(let vol) = alarm.alarmVolumeMode {
            let clamped = max(10, min(100, vol))
            result.alarmVolumeMode = .custom(volumePercentage: clamped)
        }
        return result
    }

    public static func effectiveVolumeMode(storedPercentage: Int) -> Alarm.AlarmVolumeMode {
        // Mirrors AlarmsRepositoryImpl: percentage < 10 means System volume mode.
        if storedPercentage < 10 {
            return .system
        }
        return .custom(volumePercentage: storedPercentage)
    }

    public static func storedVolumePercentage(for mode: Alarm.AlarmVolumeMode) -> Int {
        switch mode {
        case .system:
            return 0
        case .custom(let percentage):
            return max(10, min(100, percentage))
        }
    }
}

// MARK: - Schedule Edge Case Evaluator (DST, Midnight Rollover, Skip Next)

public enum AlarmScheduleEdgeCaseResolver {

    /// Evaluates how many days until the alarm's repeating schedule next matches
    /// starting from `now`, respecting DST gaps.
    public static func daysUntilNextMatch(
        alarm: Alarm,
        now: Date,
        calendar: Calendar
    ) -> Int {
        let nextDate = GetNextAlarmOccurrence.invoke(
            hourOfDay: alarm.alarmHourOfDay,
            minute: alarm.alarmMinute,
            repeatingMode: alarm.repeatingMode,
            onlyOnceAlarmDateInMillis: alarm.nextAlarmTimeInMillis,
            skipUntilTimeInMillis: alarm.skipAlarmUntilTimeInMillis,
            now: now,
            calendar: calendar
        )
        let startDay = calendar.startOfDay(for: now)
        let targetDay = calendar.startOfDay(for: nextDate)
        return calendar.dateComponents([.day], from: startDay, to: targetDay).day ?? 0
    }

    /// Returns true when an alarm is within its cancellation lock window and requires code scanning to disable/edit.
    public static func isCancellationLockEngaged(
        alarm: Alarm,
        now: Date
    ) -> Bool {
        guard alarm.isUsingCode, alarm.isAlarmEnabled, alarm.cancelLockDurationInMinutes > 0 else {
            return false
        }
        let alarmDate = Date(epochMillis: alarm.nextAlarmTimeInMillis)
        let minutesUntil = Int(floor(alarmDate.timeIntervalSince(now) / 60.0))
        return minutesUntil < alarm.cancelLockDurationInMinutes
    }

    /// Returns the snooze deadline if snoozing is permitted right now, or nil if snooze is exhausted/suppressed.
    public static func nextSnoozeDate(
        for alarm: Alarm,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        guard alarm.isSnoozeAvailable else { return nil }
        var comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        comps.second = 0
        comps.nanosecond = 0
        let base = calendar.date(from: comps) ?? now
        return calendar.date(byAdding: .minute, value: alarm.snoozeConfig.snoozeMode.snoozeDurationInMinutes, to: base)
    }
}
