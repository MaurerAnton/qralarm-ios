// SPDX-License-Identifier: GPL-3.0-only
import Foundation

// MARK: - Quick Alarm Presets & Alarm Querying / Sorting

public struct AlarmPreset: Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let symbolName: String
    public let hourOfDay: Int
    public let minute: Int
    public let repeatingWrapper: AlarmRepeatingScheduleWrapper
    public let suggestedLabel: String
    public let suggestedRingtone: Alarm.Ringtone

    public init(
        id: String,
        name: String,
        symbolName: String,
        hourOfDay: Int,
        minute: Int,
        repeatingWrapper: AlarmRepeatingScheduleWrapper,
        suggestedLabel: String,
        suggestedRingtone: Alarm.Ringtone
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.hourOfDay = hourOfDay
        self.minute = minute
        self.repeatingWrapper = repeatingWrapper
        self.suggestedLabel = suggestedLabel
        self.suggestedRingtone = suggestedRingtone
    }

    public static let standardPresets: [AlarmPreset] = [
        AlarmPreset(
            id: "early_riser",
            name: "Early Riser",
            symbolName: "sunrise.fill",
            hourOfDay: 6,
            minute: 0,
            repeatingWrapper: AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .monFri),
            suggestedLabel: "Early Riser",
            suggestedRingtone: .gentleGuitar
        ),
        AlarmPreset(
            id: "workday_commute",
            name: "Workday Commute",
            symbolName: "tram.fill",
            hourOfDay: 7,
            minute: 15,
            repeatingWrapper: AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .monFri),
            suggestedLabel: "Workday Commute",
            suggestedRingtone: .kalimba
        ),
        AlarmPreset(
            id: "weekend_wakeup",
            name: "Weekend Wake-up",
            symbolName: "sun.max.fill",
            hourOfDay: 8,
            minute: 30,
            repeatingWrapper: AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .satSun),
            suggestedLabel: "Weekend",
            suggestedRingtone: .gentleGuitar
        ),
        AlarmPreset(
            id: "power_nap",
            name: "Power Nap",
            symbolName: "bed.double.fill",
            hourOfDay: 14,
            minute: 0,
            repeatingWrapper: AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .onlyOnce),
            suggestedLabel: "Power Nap",
            suggestedRingtone: .classicAlarm
        ),
        AlarmPreset(
            id: "daily_routine",
            name: "Daily Discipline",
            symbolName: "flame.fill",
            hourOfDay: 6,
            minute: 30,
            repeatingWrapper: AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .everyday),
            suggestedLabel: "Daily Discipline",
            suggestedRingtone: .rooster
        ),
        AlarmPreset(
            id: "heavy_sleeper",
            name: "Heavy Sleeper",
            symbolName: "speaker.wave.3.fill",
            hourOfDay: 7,
            minute: 0,
            repeatingWrapper: AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .everyday),
            suggestedLabel: "Heavy Sleeper",
            suggestedRingtone: .airHorn
        )
    ]

    public func makeDraft(clock: Clock, calculator: AlarmScheduleCalculator) -> AlarmDraft {
        let onlyOnceMillis = calculator.resolveOnlyOnceAlarmDateInMillis(
            currentDateInMillis: 0,
            hourOfDay: hourOfDay,
            minute: minute,
            isDateSticky: true
        )
        var draft = AlarmDraft()
        draft.alarmHourOfDay = hourOfDay
        draft.alarmMinute = minute
        draft.onlyOnceAlarmDateInMillis = onlyOnceMillis
        draft.isOnlyOnceAlarmDateSticky = true
        draft.alarmRepeatingScheduleWrapper = repeatingWrapper
        draft.ringtone = suggestedRingtone
        draft.alarmLabel = suggestedLabel
        return draft
    }
}

// MARK: - Alarm Query, Filtering & Grouping Utilities

public enum AlarmFilterMode: String, CaseIterable, Equatable, Sendable {
    case all = "All"
    case activeOnly = "Active"
    case nonActiveOnly = "Inactive"
    case codeRequired = "Code required"
    case emergencyEnabled = "Emergency enabled"
}

public enum AlarmSortOrder: String, CaseIterable, Equatable, Sendable {
    case timeOfDayAscending = "Time (earliest first)"
    case timeOfDayDescending = "Time (latest first)"
    case nextOccurrenceAscending = "Next alarm first"
    case labelAlphabetical = "Label (A-Z)"
}

public enum AlarmQueryEngine {

    public static func filter(
        alarms: [Alarm],
        mode: AlarmFilterMode,
        searchText: String = ""
    ) -> [Alarm] {
        let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return alarms.filter { alarm in
            switch mode {
            case .all:
                break
            case .activeOnly:
                if !alarm.isAlarmEnabled { return false }
            case .nonActiveOnly:
                if alarm.isAlarmEnabled { return false }
            case .codeRequired:
                if !alarm.isUsingCode { return false }
            case .emergencyEnabled:
                if !alarm.isEmergencyTaskEnabled { return false }
            }

            if trimmedSearch.isEmpty {
                return true
            }

            if let label = alarm.alarmLabel, label.lowercased().contains(trimmedSearch) {
                return true
            }
            if let codeName = alarm.assignedCode?.name, codeName.lowercased().contains(trimmedSearch) {
                return true
            }
            if let codeValue = alarm.assignedCode?.value, codeValue.lowercased().contains(trimmedSearch) {
                return true
            }
            let timeStr24 = TimeFormatting.getTimeString(
                hourOfDay: alarm.alarmHourOfDay,
                minute: alarm.alarmMinute,
                is24HourFormat: true
            )
            let timeStr12 = TimeFormatting.getTimeString(
                hourOfDay: alarm.alarmHourOfDay,
                minute: alarm.alarmMinute,
                is24HourFormat: false
            )
            if timeStr24.contains(trimmedSearch) || timeStr12.lowercased().contains(trimmedSearch) {
                return true
            }
            return false
        }
    }

    public static func sort(
        alarms: [Alarm],
        order: AlarmSortOrder
    ) -> [Alarm] {
        alarms.sorted { lhs, rhs in
            switch order {
            case .timeOfDayAscending:
                if lhs.alarmHourOfDay != rhs.alarmHourOfDay {
                    return lhs.alarmHourOfDay < rhs.alarmHourOfDay
                }
                if lhs.alarmMinute != rhs.alarmMinute {
                    return lhs.alarmMinute < rhs.alarmMinute
                }
                return lhs.alarmId < rhs.alarmId

            case .timeOfDayDescending:
                if lhs.alarmHourOfDay != rhs.alarmHourOfDay {
                    return lhs.alarmHourOfDay > rhs.alarmHourOfDay
                }
                if lhs.alarmMinute != rhs.alarmMinute {
                    return lhs.alarmMinute > rhs.alarmMinute
                }
                return lhs.alarmId < rhs.alarmId

            case .nextOccurrenceAscending:
                if lhs.nextAlarmTimeInMillis != rhs.nextAlarmTimeInMillis {
                    return lhs.nextAlarmTimeInMillis < rhs.nextAlarmTimeInMillis
                }
                return lhs.alarmId < rhs.alarmId

            case .labelAlphabetical:
                let l1 = (lhs.alarmLabel ?? "").lowercased()
                let l2 = (rhs.alarmLabel ?? "").lowercased()
                if l1 != l2 { return l1 < l2 }
                return lhs.alarmId < rhs.alarmId
            }
        }
    }

    public static func groupedByHour(
        alarms: [Alarm]
    ) -> [(hour: Int, alarms: [Alarm])] {
        let grouped = Dictionary(grouping: alarms, by: \.alarmHourOfDay)
        return grouped.keys.sorted().map { hour in
            (hour, grouped[hour, default: []].sorted { $0.alarmMinute < $1.alarmMinute })
        }
    }

    public static func summaryText(for alarm: Alarm) -> String {
        let time = TimeFormatting.getTimeString(
            hourOfDay: alarm.alarmHourOfDay,
            minute: alarm.alarmMinute,
            is24HourFormat: true
        )
        let repeatText: String
        if let wrapper = convertAlarmRepeatingMode(alarm.repeatingMode) {
            repeatText = wrapper.shortDescription
        } else {
            repeatText = "Once"
        }
        let labelPart = alarm.alarmLabel.map { " · \($0)" } ?? ""
        let codePart = alarm.isUsingCode ? " · QR" : ""
        let statusPart = alarm.isAlarmEnabled ? "" : " (Off)"
        return "\(time)\(labelPart) · \(repeatText)\(codePart)\(statusPart)"
    }

    public static func accessibilityDescription(for alarm: Alarm) -> String {
        let time24 = TimeFormatting.getTimeString(
            hourOfDay: alarm.alarmHourOfDay,
            minute: alarm.alarmMinute,
            is24HourFormat: true
        )
        let time12 = TimeFormatting.getTimeString(
            hourOfDay: alarm.alarmHourOfDay,
            minute: alarm.alarmMinute,
            is24HourFormat: false
        )
        let label = alarm.alarmLabel ?? "Alarm"
        let enabledText = alarm.isAlarmEnabled ? "enabled" : "disabled"
        let codeText = alarm.isUsingCode ? "QR or barcode required to disable" : "Tap to disable"
        let snoozeText = TimeFormatting.numberOfSnoozesLabel(alarm.snoozeConfig.snoozeMode.numberOfSnoozes)
        return "\(label), \(time24), \(time12), \(enabledText). \(codeText). \(snoozeText)."
    }
}

// MARK: - Alarm Statistics & Streak Analytics (Mirrors Pro/Wake-up Insights Overview)

public struct AlarmSummaryStatistics: Equatable, Sendable {
    public let totalCount: Int
    public let enabledCount: Int
    public let disabledCount: Int
    public let codeRequiredCount: Int
    public let emergencyEnabledCount: Int
    public let repeatingCount: Int
    public let oneShotCount: Int
    public let averageSnoozeCount: Double
    public let earliestEnabledHour: Int?
    public let latestEnabledHour: Int?

    public init(
        totalCount: Int,
        enabledCount: Int,
        disabledCount: Int,
        codeRequiredCount: Int,
        emergencyEnabledCount: Int,
        repeatingCount: Int,
        oneShotCount: Int,
        averageSnoozeCount: Double,
        earliestEnabledHour: Int?,
        latestEnabledHour: Int?
    ) {
        self.totalCount = totalCount
        self.enabledCount = enabledCount
        self.disabledCount = disabledCount
        self.codeRequiredCount = codeRequiredCount
        self.emergencyEnabledCount = emergencyEnabledCount
        self.repeatingCount = repeatingCount
        self.oneShotCount = oneShotCount
        self.averageSnoozeCount = averageSnoozeCount
        self.earliestEnabledHour = earliestEnabledHour
        self.latestEnabledHour = latestEnabledHour
    }

    public static func compute(from alarms: [Alarm]) -> AlarmSummaryStatistics {
        let enabled = alarms.filter(\.isAlarmEnabled)
        let totalSnoozes = alarms.reduce(0) { $0 + $1.snoozeConfig.snoozeMode.numberOfSnoozes }
        let avgSnooze = alarms.isEmpty ? 0.0 : Double(totalSnoozes) / Double(alarms.count)
        let enabledHours = enabled.map(\.alarmHourOfDay)

        return AlarmSummaryStatistics(
            totalCount: alarms.count,
            enabledCount: enabled.count,
            disabledCount: alarms.count - enabled.count,
            codeRequiredCount: alarms.filter(\.isUsingCode).count,
            emergencyEnabledCount: alarms.filter(\.isEmergencyTaskEnabled).count,
            repeatingCount: alarms.filter { $0.repeatingMode.isRepeating }.count,
            oneShotCount: alarms.filter { !$0.repeatingMode.isRepeating }.count,
            averageSnoozeCount: avgSnooze,
            earliestEnabledHour: enabledHours.min(),
            latestEnabledHour: enabledHours.max()
        )
    }
}

// MARK: - Deep Link URL Parser (qralarm://alarm/<id>, qralarm://new, qralarm://codes, qralarm://backup)

public enum QRAlarmDeepLink: Equatable, Sendable {
    case newAlarm
    case editAlarm(alarmId: Int64)
    case disableScanner(alarmId: Int64)
    case emergency(alarmId: Int64)
    case codesManagement
    case emergencySettings
    case backup
    case optimizationGuide
    case theme
    case home

    public static func parse(_ url: URL) -> QRAlarmDeepLink? {
        guard url.scheme?.lowercased() == "qralarm" else { return nil }
        let host = (url.host ?? "").lowercased()
        let pathComponents = url.pathComponents.filter { $0 != "/" }

        switch host {
        case "new":
            return .newAlarm
        case "home":
            return .home
        case "codes":
            return .codesManagement
        case "emergency-settings":
            return .emergencySettings
        case "backup":
            return .backup
        case "optimization":
            return .optimizationGuide
        case "theme":
            return .theme
        case "alarm":
            if let first = pathComponents.first, let id = Int64(first) {
                return .editAlarm(alarmId: id)
            }
            return .newAlarm
        case "scan":
            if let first = pathComponents.first, let id = Int64(first) {
                return .disableScanner(alarmId: id)
            }
            return nil
        case "emergency":
            if let first = pathComponents.first, let id = Int64(first) {
                return .emergency(alarmId: id)
            }
            return .emergency(alarmId: 0)
        default:
            return nil
        }
    }

    public static func buildURL(for deepLink: QRAlarmDeepLink) -> URL? {
        switch deepLink {
        case .newAlarm: return URL(string: "qralarm://new")
        case .editAlarm(let id): return URL(string: "qralarm://alarm/\(id)")
        case .disableScanner(let id): return URL(string: "qralarm://scan/\(id)")
        case .emergency(let id): return URL(string: "qralarm://emergency/\(id)")
        case .codesManagement: return URL(string: "qralarm://codes")
        case .emergencySettings: return URL(string: "qralarm://emergency-settings")
        case .backup: return URL(string: "qralarm://backup")
        case .optimizationGuide: return URL(string: "qralarm://optimization")
        case .theme: return URL(string: "qralarm://theme")
        case .home: return URL(string: "qralarm://home")
        }
    }
}
