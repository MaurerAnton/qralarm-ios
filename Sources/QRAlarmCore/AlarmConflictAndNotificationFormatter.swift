// SPDX-License-Identifier: GPL-3.0-only
import Foundation

// MARK: - Alarm Conflict Detection & Next Alarm Chain Analysis

public struct AlarmOverlapWarning: Equatable, Sendable {
    public let firstAlarmId: Int64
    public let secondAlarmId: Int64
    public let overlappingMinuteOfDay: Int
    public let message: String

    public init(
        firstAlarmId: Int64,
        secondAlarmId: Int64,
        overlappingMinuteOfDay: Int,
        message: String
    ) {
        self.firstAlarmId = firstAlarmId
        self.secondAlarmId = secondAlarmId
        self.overlappingMinuteOfDay = overlappingMinuteOfDay
        self.message = message
    }
}

public enum AlarmConflictDetector {

    /// Detects enabled alarms scheduled at the same minute of day.
    public static func detectExactOverlaps(alarms: [Alarm]) -> [AlarmOverlapWarning] {
        let enabled = alarms.filter(\.isAlarmEnabled)
        var warnings: [AlarmOverlapWarning] = []

        for i in 0..<enabled.count {
            for j in (i + 1)..<enabled.count {
                let first = enabled[i]
                let second = enabled[j]
                if first.alarmHourOfDay == second.alarmHourOfDay && first.alarmMinute == second.alarmMinute {
                    let timeString = TimeFormatting.getTimeString(
                        hourOfDay: first.alarmHourOfDay,
                        minute: first.alarmMinute,
                        is24HourFormat: true
                    )
                    let minuteOfDay = first.alarmHourOfDay * 60 + first.alarmMinute
                    warnings.append(AlarmOverlapWarning(
                        firstAlarmId: first.alarmId,
                        secondAlarmId: second.alarmId,
                        overlappingMinuteOfDay: minuteOfDay,
                        message: "Two active alarms are both scheduled for \(timeString)."
                    ))
                }
            }
        }
        return warnings
    }

    /// Detects pairs of enabled alarms within a configurable window (default 5 minutes).
    public static func detectClosePairs(
        alarms: [Alarm],
        maxGapMinutes: Int = 5
    ) -> [AlarmOverlapWarning] {
        let enabled = alarms.filter(\.isAlarmEnabled)
        guard enabled.count >= 2 else { return [] }

        let sorted = enabled.sorted { lhs, rhs in
            let l = lhs.alarmHourOfDay * 60 + lhs.alarmMinute
            let r = rhs.alarmHourOfDay * 60 + rhs.alarmMinute
            return l < r
        }

        var warnings: [AlarmOverlapWarning] = []
        for idx in 0..<(sorted.count - 1) {
            let first = sorted[idx]
            let second = sorted[idx + 1]
            let firstMin = first.alarmHourOfDay * 60 + first.alarmMinute
            let secondMin = second.alarmHourOfDay * 60 + second.alarmMinute
            let gap = secondMin - firstMin
            if gap > 0 && gap <= maxGapMinutes {
                warnings.append(AlarmOverlapWarning(
                    firstAlarmId: first.alarmId,
                    secondAlarmId: second.alarmId,
                    overlappingMinuteOfDay: secondMin,
                    message: "Alarms are only \(gap) minute\(gap == 1 ? "" : "s") apart."
                ))
            }
        }
        return warnings
    }
}

// MARK: - Notification Copy & Payload Formatter (Mirrors AlarmNotificationFactory.kt)

public struct AlarmNotificationPayload: Equatable, Sendable {
    public let identifier: String
    public let title: String
    public let body: String
    public let categoryIdentifier: String?
    public let alarmId: Int64?
    public let isSnoozeAlarm: Bool

    public init(
        identifier: String,
        title: String,
        body: String,
        categoryIdentifier: String?,
        alarmId: Int64?,
        isSnoozeAlarm: Bool
    ) {
        self.identifier = identifier
        self.title = title
        self.body = body
        self.categoryIdentifier = categoryIdentifier
        self.alarmId = alarmId
        self.isSnoozeAlarm = isSnoozeAlarm
    }
}

public enum AlarmNotificationFormatter {

    public static func firingNotification(
        alarm: Alarm,
        isSnoozeAlarm: Bool,
        is24HourFormat: Bool = true
    ) -> AlarmNotificationPayload {
        let time = TimeFormatting.getTimeString(
            hourOfDay: alarm.alarmHourOfDay,
            minute: alarm.alarmMinute,
            is24HourFormat: is24HourFormat
        )
        let title: String
        if let label = alarm.alarmLabel, !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            title = "Alarm is up: \(label)"
        } else {
            title = "Alarm is up! Wake Up!"
        }
        let body: String
        if isSnoozeAlarm {
            body = "Snoozed alarm ringing for \(time). Scan your code to stop."
        } else if alarm.isUsingCode {
            body = "Alarm set for \(time). Scan your QR/Bar code to silence it!"
        } else {
            body = "Alarm set for \(time). Tap to stop."
        }
        return AlarmNotificationPayload(
            identifier: UNAlarmScheduler.alarmNotificationId(alarm.alarmId),
            title: title,
            body: body,
            categoryIdentifier: AlarmNotificationPayloadParser.categoryIdentifier,
            alarmId: alarm.alarmId,
            isSnoozeAlarm: isSnoozeAlarm
        )
    }

    public static func upcomingNotification(
        alarm: Alarm,
        isSnoozeAlarm: Bool,
        is24HourFormat: Bool = true
    ) -> AlarmNotificationPayload {
        let time = TimeFormatting.getTimeString(
            hourOfDay: alarm.alarmHourOfDay,
            minute: alarm.alarmMinute,
            is24HourFormat: is24HourFormat
        )
        let body = isSnoozeAlarm
            ? "Alarm has been snoozed until \(time)"
            : "Alarm has been set for \(time)"
        return AlarmNotificationPayload(
            identifier: UNAlarmScheduler.upcomingNotificationId(alarm.alarmId),
            title: "Upcoming alarm",
            body: body,
            categoryIdentifier: nil,
            alarmId: alarm.alarmId,
            isSnoozeAlarm: isSnoozeAlarm
        )
    }

    public static func missedAlarmNotification() -> AlarmNotificationPayload {
        AlarmNotificationPayload(
            identifier: "qralarm.missed",
            title: "Alarm missed!",
            body: "Your previously set alarm was missed likely due to time change on your phone or the phone being off at the time of alarm.",
            categoryIdentifier: nil,
            alarmId: nil,
            isSnoozeAlarm: false
        )
    }

    public static func emergencyDisabledRepeatingNotification() -> AlarmNotificationPayload {
        AlarmNotificationPayload(
            identifier: "qralarm.emergency.disabled",
            title: "Repeating alarm disabled!",
            body: "Emergency task has disabled your repeating alarm. In order to schedule it again visit the alarms page.",
            categoryIdentifier: nil,
            alarmId: nil,
            isSnoozeAlarm: false
        )
    }
}

// MARK: - Backup Verification & Integrity Checker

public struct BackupVerificationSummary: Equatable, Sendable {
    public let formatVersion: Int
    public let createdAtEpochMillis: Int64
    public let alarmCount: Int
    public let codeCount: Int
    public let customRingtoneCount: Int
    public let hasDefaultAlarmCode: Bool
    public let themeName: String?
    public let isValid: Bool

    public init(
        formatVersion: Int,
        createdAtEpochMillis: Int64,
        alarmCount: Int,
        codeCount: Int,
        customRingtoneCount: Int,
        hasDefaultAlarmCode: Bool,
        themeName: String?,
        isValid: Bool
    ) {
        self.formatVersion = formatVersion
        self.createdAtEpochMillis = createdAtEpochMillis
        self.alarmCount = alarmCount
        self.codeCount = codeCount
        self.customRingtoneCount = customRingtoneCount
        self.hasDefaultAlarmCode = hasDefaultAlarmCode
        self.themeName = themeName
        self.isValid = isValid
    }
}

public enum BackupVerifier {
    public static func verify(reader: BackupReader) -> BackupVerificationSummary {
        let metadata = reader.metadata
        let bundle = reader.bundle
        let isValidVersion = metadata.backupFormatVersion <= BackupConstants.currentBackupFormatVersion
        let codesAreValid = bundle.codes.allSatisfy { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let alarmsAreValid = bundle.alarms.allSatisfy { alarm in
            (0...23).contains(alarm.alarmHourOfDay) &&
            (0...59).contains(alarm.alarmMinute) &&
            alarm.numberOfSnoozes >= 0 &&
            alarm.snoozeDurationInMinutes >= 0
        }

        return BackupVerificationSummary(
            formatVersion: metadata.backupFormatVersion,
            createdAtEpochMillis: metadata.createdAtEpochMillis,
            alarmCount: bundle.alarms.count,
            codeCount: bundle.codes.count,
            customRingtoneCount: bundle.alarms.filter(\.hasCustomRingtoneFile).count,
            hasDefaultAlarmCode: bundle.preferences.defaultAlarmCodeId != nil,
            themeName: bundle.preferences.theme?.rawValue,
            isValid: isValidVersion && codesAreValid && alarmsAreValid
        )
    }
}
