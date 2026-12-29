// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

// MARK: - Clock Abstraction

public protocol Clock: Sendable {
    var now: Date { get }
    var timeZone: TimeZone { get }
    var calendar: Calendar { get }
    func millis() -> Int64
}

public struct SystemClock: Clock {
    public let timeZone: TimeZone
    public let calendar: Calendar

    public init(timeZone: TimeZone = .current) {
        self.timeZone = timeZone
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        self.calendar = cal
    }

    public var now: Date {
        Date()
    }

    public func millis() -> Int64 {
        Int64((now.timeIntervalSince1970 * 1000.0).rounded())
    }
}

public final class FixedClock: Clock, @unchecked Sendable {
    private let lock = NSLock()
    private var currentDate: Date
    public let timeZone: TimeZone
    public let calendar: Calendar

    public init(date: Date, timeZone: TimeZone = .current) {
        self.currentDate = date
        self.timeZone = timeZone
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        self.calendar = cal
    }

    public var now: Date {
        lock.lock()
        defer { lock.unlock() }
        return currentDate
    }

    public func millis() -> Int64 {
        Int64((now.timeIntervalSince1970 * 1000.0).rounded())
    }

    public func setNow(_ date: Date) {
        lock.lock()
        currentDate = date
        lock.unlock()
    }

    public func advance(seconds: TimeInterval) {
        lock.lock()
        currentDate = currentDate.addingTimeInterval(seconds)
        lock.unlock()
    }

    public func advance(minutes: Int) {
        advance(seconds: TimeInterval(minutes * 60))
    }

    public func advance(hours: Int) {
        advance(seconds: TimeInterval(hours * 3600))
    }

    public func advance(days: Int) {
        advance(seconds: TimeInterval(days * 86400))
    }
}

// MARK: - Result & Error

public protocol DomainError: Error, Equatable {}

public enum AppResult<Success, Failure: DomainError> {
    case success(Success)
    case error(Failure)

    public var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }

    public var isError: Bool {
        if case .error = self { return true }
        return false
    }

    public var successValue: Success? {
        if case .success(let value) = self { return value }
        return nil
    }

    public var errorValue: Failure? {
        if case .error(let error) = self { return error }
        return nil
    }
}

extension AppResult: Equatable where Success: Equatable {
    public static func == (lhs: AppResult<Success, Failure>, rhs: AppResult<Success, Failure>) -> Bool {
        switch (lhs, rhs) {
        case (.success(let l), .success(let r)): return l == r
        case (.error(let l), .error(let r)): return l == r
        default: return false
        }
    }
}

// MARK: - DayOfWeek

public enum DayOfWeek: Int, CaseIterable, Codable, Hashable, Sendable, Comparable {
    case monday = 1
    case tuesday = 2
    case wednesday = 3
    case thursday = 4
    case friday = 5
    case saturday = 6
    case sunday = 7

    public static func < (lhs: DayOfWeek, rhs: DayOfWeek) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var calendarWeekday: Int {
        // Gregorian Calendar weekday: 1 = Sunday, 2 = Monday, ..., 7 = Saturday
        switch self {
        case .sunday: return 1
        case .monday: return 2
        case .tuesday: return 3
        case .wednesday: return 4
        case .thursday: return 5
        case .friday: return 6
        case .saturday: return 7
        }
    }

    public init?(calendarWeekday: Int) {
        switch calendarWeekday {
        case 1: self = .sunday
        case 2: self = .monday
        case 3: self = .tuesday
        case 4: self = .wednesday
        case 5: self = .thursday
        case 6: self = .friday
        case 7: self = .saturday
        default: return nil
        }
    }

    public var shortName: String {
        switch self {
        case .monday: return "Mon"
        case .tuesday: return "Tue"
        case .wednesday: return "Wed"
        case .thursday: return "Thu"
        case .friday: return "Fri"
        case .saturday: return "Sat"
        case .sunday: return "Sun"
        }
    }

    public var singleLetter: String {
        switch self {
        case .monday: return "M"
        case .tuesday: return "T"
        case .wednesday: return "W"
        case .thursday: return "T"
        case .friday: return "F"
        case .saturday: return "S"
        case .sunday: return "S"
        }
    }

    public var fullName: String {
        switch self {
        case .monday: return "Monday"
        case .tuesday: return "Tuesday"
        case .wednesday: return "Wednesday"
        case .thursday: return "Thursday"
        case .friday: return "Friday"
        case .saturday: return "Saturday"
        case .sunday: return "Sunday"
        }
    }

    public static let workWeek: [DayOfWeek] = [.monday, .tuesday, .wednesday, .thursday, .friday]
    public static let weekend: [DayOfWeek] = [.saturday, .sunday]
}

// MARK: - Alarm Repeating Schedule Wrapper

public struct AlarmRepeatingScheduleWrapper: Equatable, Hashable, Codable, Sendable {
    public enum AlarmRepeatingMode: String, CaseIterable, Codable, Sendable {
        case onlyOnce = "ONLY_ONCE"
        case monFri = "MON_FRI"
        case satSun = "SAT_SUN"
        case everyday = "EVERYDAY"
        case custom = "CUSTOM"
    }

    public var alarmRepeatingMode: AlarmRepeatingMode
    public var alarmDaysOfWeek: [DayOfWeek]

    public init(
        alarmRepeatingMode: AlarmRepeatingMode = .onlyOnce,
        alarmDaysOfWeek: [DayOfWeek] = []
    ) {
        self.alarmRepeatingMode = alarmRepeatingMode
        self.alarmDaysOfWeek = alarmDaysOfWeek
    }

    public var shortDescription: String {
        switch alarmRepeatingMode {
        case .onlyOnce:
            return "Only once"
        case .monFri:
            return "Mon - Fri"
        case .satSun:
            return "Sat, Sun"
        case .everyday:
            return "Everyday"
        case .custom:
            let ordered = DayOfWeek.allCases.filter { alarmDaysOfWeek.contains($0) }
            if ordered.isEmpty {
                return "Custom"
            }
            if ordered.count == 7 {
                return "Everyday"
            }
            if ordered == DayOfWeek.workWeek {
                return "Mon - Fri"
            }
            if ordered == DayOfWeek.weekend {
                return "Sat, Sun"
            }
            return ordered.map(\.shortName).joined(separator: ", ")
        }
    }
}

// MARK: - Alarm Save Marker

public final class AlarmSaveMarker: @unchecked Sendable {
    public enum SavedAlarm: Equatable, Sendable {
        case new
        case existing(alarmId: Int64)
    }

    private let lock = NSLock()
    private var savedAlarm: SavedAlarm?

    public init() {}

    public func markSaveStarted(idOfAlarmToEdit: Int64) {
        lock.lock()
        savedAlarm = idOfAlarmToEdit == 0 ? .new : .existing(alarmId: idOfAlarmToEdit)
        lock.unlock()
    }

    public func consume() -> SavedAlarm? {
        lock.lock()
        defer { lock.unlock() }
        let value = savedAlarm
        savedAlarm = nil
        return value
    }

    public func peek() -> SavedAlarm? {
        lock.lock()
        defer { lock.unlock() }
        return savedAlarm
    }
}

// MARK: - Time, Formatting & Schedule Utilities

public enum TimeFormatting {

    public static func getTimeString(hourOfDay: Int, minute: Int, is24HourFormat: Bool) -> String {
        let normalizedHour = ((hourOfDay % 24) + 24) % 24
        let normalizedMinute = ((minute % 60) + 60) % 60
        if is24HourFormat {
            return String(format: "%02d:%02d", normalizedHour, normalizedMinute)
        } else {
            let period = normalizedHour >= 12 ? "PM" : "AM"
            var displayHour = normalizedHour % 12
            if displayHour == 0 {
                displayHour = 12
            }
            return String(format: "%02d:%02d %@", displayHour, normalizedMinute, period)
        }
    }

    public static func getTimeString(
        timeInMillis: Int64,
        is24HourFormat: Bool,
        timeZone: TimeZone = .current
    ) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let date = Date(timeIntervalSince1970: Double(timeInMillis) / 1000.0)
        let comps = cal.dateComponents([.hour, .minute], from: date)
        return getTimeString(
            hourOfDay: comps.hour ?? 0,
            minute: comps.minute ?? 0,
            is24HourFormat: is24HourFormat
        )
    }

    public static func getHourAndMinuteOfAlarmTimeInMillis(
        alarmTimeInMillis: Int64,
        timeZone: TimeZone = .current
    ) -> (hour: Int, minute: Int) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let date = Date(timeIntervalSince1970: Double(alarmTimeInMillis) / 1000.0)
        let comps = cal.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 0, comps.minute ?? 0)
    }

    public static func getDaysHoursAndMinutesUntilAlarm(
        alarmTimeInMillis: Int64,
        currentTimeInMillis: Int64
    ) -> (days: Int, hours: Int, minutes: Int) {
        let totalSeconds = (alarmTimeInMillis - currentTimeInMillis) / 1000
        let days = Int(totalSeconds / 86400)
        let hours = Int((totalSeconds % 86400) / 3600)
        let minutes = Int((totalSeconds % 3600) / 60)

        if days == 0 && hours == 0 && minutes == 0 {
            return (0, 0, 1)
        }
        return (days, hours, minutes)
    }

    public static func getEarliestOnlyOnceAlarmDate(
        hourOfDay: Int,
        minute: Int,
        now: Date,
        calendar: Calendar
    ) -> Date {
        let startOfDay = calendar.startOfDay(for: now)
        var comps = calendar.dateComponents([.year, .month, .day], from: startOfDay)
        comps.hour = hourOfDay
        comps.minute = minute
        comps.second = 0
        comps.nanosecond = 0
        let todayAtAlarmTime = calendar.date(from: comps) ?? startOfDay
        if todayAtAlarmTime > now {
            return startOfDay
        } else {
            return calendar.date(byAdding: .day, value: 1, to: startOfDay) ?? startOfDay
        }
    }

    public static func getDayString(
        timeInMillis: Int64,
        now: Date = Date(),
        timeZone: TimeZone = .current
    ) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let date = Date(timeIntervalSince1970: Double(timeInMillis) / 1000.0)
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        let targetYear = cal.component(.year, from: date)
        let currentYear = cal.component(.year, from: now)
        if targetYear != currentYear {
            formatter.dateFormat = "EEEE M/d/yy"
        } else {
            formatter.dateFormat = "EEEE M/d"
        }
        return formatter.string(from: date)
    }

    public static func formatCountdown(
        days: Int,
        hours: Int,
        minutes: Int
    ) -> String {
        var parts: [String] = []
        if days > 0 {
            parts.append("\(days) \(days == 1 ? "day" : "days")")
        }
        if hours > 0 {
            parts.append("\(hours) \(hours == 1 ? "hour" : "hours")")
        }
        parts.append("\(minutes) \(minutes == 1 ? "minute" : "minutes")")
        return parts.joined(separator: " ")
    }

    public static func getAlarmInString(
        alarmTimeInMillis: Int64,
        currentTimeInMillis: Int64
    ) -> String {
        let tuple = getDaysHoursAndMinutesUntilAlarm(
            alarmTimeInMillis: alarmTimeInMillis,
            currentTimeInMillis: currentTimeInMillis
        )
        return "Alarm in: \(formatCountdown(days: tuple.days, hours: tuple.hours, minutes: tuple.minutes))"
    }

    public static func pluralizedCount(_ count: Int, singular: String, plural: String) -> String {
        "\(count) \(count == 1 ? singular : plural)"
    }

    public static func numberOfSnoozesLabel(_ count: Int) -> String {
        if count <= 0 { return "No snoozes" }
        return pluralizedCount(count, singular: "snooze", plural: "snoozes")
    }

    public static func snoozeTimesMinutesAbbreviated(count: Int, minutes: Int) -> String {
        if count <= 0 { return "No snoozes" }
        return "\(count) × \(minutes) min"
    }

    public static func secondsLabel(_ seconds: Int) -> String {
        if seconds <= 0 { return "Disabled" }
        return pluralizedCount(seconds, singular: "second", plural: "seconds")
    }

    public static func secondsAbbreviated(_ seconds: Int) -> String {
        if seconds <= 0 { return "Disabled" }
        return "\(seconds) sec"
    }

    public static func minutesAbbreviated(_ minutes: Int) -> String {
        if minutes <= 0 { return "Disabled" }
        return "\(minutes) min"
    }

    public static func hoursAbbreviated(_ hours: Int) -> String {
        if hours <= 0 { return "Disabled" }
        return "\(hours) h"
    }

    public static func alarmsActiveLabel(_ count: Int) -> String {
        pluralizedCount(count, singular: "alarm active", plural: "alarms active")
    }

    public static func dateStringFromMillis(_ millis: Int64, timeZone: TimeZone = .current) -> String {
        let date = Date(timeIntervalSince1970: Double(millis) / 1000.0)
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    public static func defaultBackupFileName(date: Date = Date(), timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return "qralarm_backup_\(formatter.string(from: date)).\(BackupConstants.backupFileExtension)"
    }
}

// MARK: - Date / Millis Conversion Helpers

public extension Date {
    var epochMillis: Int64 {
        Int64((timeIntervalSince1970 * 1000.0).rounded())
    }

    init(epochMillis: Int64) {
        self.init(timeIntervalSince1970: Double(epochMillis) / 1000.0)
    }
}

// MARK: - Observable Publisher Helper

public final class ObservableBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private let subject: CurrentValueSubject<Value, Never>

    public init(_ value: Value) {
        self.subject = CurrentValueSubject(value)
    }

    public var value: Value {
        get {
            lock.lock()
            defer { lock.unlock() }
            return subject.value
        }
        set {
            lock.lock()
            subject.send(newValue)
            lock.unlock()
        }
    }

    public func update(_ transform: (Value) -> Value) {
        lock.lock()
        let next = transform(subject.value)
        subject.send(next)
        lock.unlock()
    }

    public var publisher: AnyPublisher<Value, Never> {
        subject.eraseToAnyPublisher()
    }
}

// MARK: - Thread-Safe Weak Reference

public final class SyncArray<Element>: @unchecked Sendable {
    private let lock = NSLock()
    private var elements: [Element] = []

    public init(_ elements: [Element] = []) {
        self.elements = elements
    }

    public func append(_ element: Element) {
        lock.lock()
        elements.append(element)
        lock.unlock()
    }

    public func removeAll() {
        lock.lock()
        elements.removeAll()
        lock.unlock()
    }

    public var snapshot: [Element] {
        lock.lock()
        defer { lock.unlock() }
        return elements
    }
}
