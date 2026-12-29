// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import UserNotifications

// MARK: - UserNotifications Alarm Scheduler

public final class UNAlarmScheduler: AlarmScheduler, @unchecked Sendable {
    private let center: UNUserNotificationCenter
    private let clock: Clock
    private let lock = NSLock()
    private var scheduledAlarms: [Int64: (timeInMillis: Int64, isSnooze: Bool)] = [:]
    private var scheduledUpcoming: [Int64: Int64] = [:]
    private var exactAlarmsAllowed: Bool = true
    private var fullScreenAllowed: Bool = true

    public init(
        center: UNUserNotificationCenter = .current(),
        clock: Clock = SystemClock(),
        exactAlarmsAllowed: Bool = true,
        fullScreenAllowed: Bool = true
    ) {
        self.center = center
        self.clock = clock
        self.exactAlarmsAllowed = exactAlarmsAllowed
        self.fullScreenAllowed = fullScreenAllowed
    }

    public static func alarmNotificationId(_ alarmId: Int64) -> String {
        "qralarm.alarm.\(alarmId)"
    }

    public static func upcomingNotificationId(_ alarmId: Int64) -> String {
        "qralarm.upcoming.\(alarmId)"
    }

    public func setAlarm(alarmId: Int64, alarmTimeInMillis: Int64, isSnoozeAlarm: Bool) {
        lock.lock()
        scheduledAlarms[alarmId] = (alarmTimeInMillis, isSnoozeAlarm)
        lock.unlock()

        center.removePendingNotificationRequests(withIdentifiers: [Self.alarmNotificationId(alarmId)])
        center.removeDeliveredNotifications(withIdentifiers: [Self.alarmNotificationId(alarmId)])

        let triggerDate = Date(epochMillis: alarmTimeInMillis)
        let interval = triggerDate.timeIntervalSince(clock.now)
        guard interval > 0 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Alarm is up! Wake Up!"
        content.body = isSnoozeAlarm ? "Your snoozed alarm is ringing." : "Time to scan your code!"
        content.sound = .defaultCritical
        content.categoryIdentifier = "QRALARM_ALARM"
        content.userInfo = [
            "alarmId": alarmId,
            "isSnoozeAlarm": isSnoozeAlarm
        ]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1.0, interval), repeats: false)
        let request = UNNotificationRequest(
            identifier: Self.alarmNotificationId(alarmId),
            content: content,
            trigger: trigger
        )
        center.add(request, withCompletionHandler: nil)
    }

    public func stopRinging() {
        lock.lock()
        let activeIds = scheduledAlarms.keys.map { Self.alarmNotificationId($0) }
        lock.unlock()
        center.removeDeliveredNotifications(withIdentifiers: activeIds)
    }

    public func cancelAlarm(alarmId: Int64) {
        lock.lock()
        scheduledAlarms.removeValue(forKey: alarmId)
        lock.unlock()
        center.removePendingNotificationRequests(withIdentifiers: [Self.alarmNotificationId(alarmId)])
        center.removeDeliveredNotifications(withIdentifiers: [Self.alarmNotificationId(alarmId)])
    }

    public func scheduleUpcomingAlarmNotification(
        alarmId: Int64,
        upcomingAlarmNotificationTimeInMillis: Int64
    ) {
        lock.lock()
        scheduledUpcoming[alarmId] = upcomingAlarmNotificationTimeInMillis
        lock.unlock()

        center.removePendingNotificationRequests(withIdentifiers: [Self.upcomingNotificationId(alarmId)])

        let interval = Date(epochMillis: upcomingAlarmNotificationTimeInMillis).timeIntervalSince(clock.now)
        guard interval > 0 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Upcoming alarm"
        content.body = "Your alarm is scheduled soon."
        content.sound = nil

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1.0, interval), repeats: false)
        let request = UNNotificationRequest(
            identifier: Self.upcomingNotificationId(alarmId),
            content: content,
            trigger: trigger
        )
        center.add(request, withCompletionHandler: nil)
    }

    public func cancelUpcomingAlarmNotification(alarmId: Int64) {
        lock.lock()
        scheduledUpcoming.removeValue(forKey: alarmId)
        lock.unlock()
        center.removePendingNotificationRequests(withIdentifiers: [Self.upcomingNotificationId(alarmId)])
        center.removeDeliveredNotifications(withIdentifiers: [Self.upcomingNotificationId(alarmId)])
    }

    public func canScheduleExactAlarms() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return exactAlarmsAllowed
    }

    public func canUseFullScreenIntent() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return fullScreenAllowed
    }

    public func setExactAlarmsAllowed(_ allowed: Bool) {
        lock.lock()
        exactAlarmsAllowed = allowed
        lock.unlock()
    }

    public func setFullScreenAllowed(_ allowed: Bool) {
        lock.lock()
        fullScreenAllowed = allowed
        lock.unlock()
    }

    public func scheduledAlarmEntry(for alarmId: Int64) -> (timeInMillis: Int64, isSnooze: Bool)? {
        lock.lock()
        defer { lock.unlock() }
        return scheduledAlarms[alarmId]
    }
}

// MARK: - UNUserNotificationCenter Alarm Notifier

public final class UNAlarmNotifier: AlarmNotifier {
    private let center: UNUserNotificationCenter
    private let timeZone: TimeZone
    private let is24HourFormat: Bool

    public init(
        center: UNUserNotificationCenter = .current(),
        timeZone: TimeZone = .current,
        is24HourFormat: Bool = true
    ) {
        self.center = center
        self.timeZone = timeZone
        self.is24HourFormat = is24HourFormat
    }

    public func showUpcomingAlarmNotification(
        alarmId: Int64,
        alarmHourOfDay: Int,
        alarmMinute: Int,
        isSnoozeAlarm: Bool
    ) {
        let timeString = TimeFormatting.getTimeString(
            hourOfDay: alarmHourOfDay,
            minute: alarmMinute,
            is24HourFormat: is24HourFormat
        )
        let content = UNMutableNotificationContent()
        content.title = "Upcoming alarm"
        content.body = isSnoozeAlarm
            ? "Alarm has been snoozed until \(timeString)"
            : "Alarm has been set for \(timeString)"
        content.sound = nil
        content.userInfo = ["alarmId": alarmId]

        let request = UNNotificationRequest(
            identifier: UNAlarmScheduler.upcomingNotificationId(alarmId),
            content: content,
            trigger: nil
        )
        center.add(request, withCompletionHandler: nil)
    }

    public func notifyAboutMissedAlarm() {
        let content = UNMutableNotificationContent()
        content.title = "Alarm missed!"
        content.body = "Your previously set alarm was missed likely due to time change on your phone or the phone being off at the time of alarm."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "qralarm.missed.\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        center.add(request, withCompletionHandler: nil)
    }

    public func notifyAboutEmergencyDisabledRepeatingAlarm() {
        let content = UNMutableNotificationContent()
        content.title = "Repeating alarm disabled!"
        content.body = "Emergency task has disabled your repeating alarm. In order to schedule it again visit the alarms page."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "qralarm.emergency.disabled.\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        center.add(request, withCompletionHandler: nil)
    }
}

// MARK: - Test Doubles for Scheduler / Notifier / Muter

public final class MockAlarmScheduler: AlarmScheduler {
    public var canScheduleExactAlarmsFlag: Bool = true
    public var canUseFullScreenIntentFlag: Bool = true
    public var setAlarmCalls: [(alarmId: Int64, timeInMillis: Int64, isSnooze: Bool)] = []
    public var cancelledAlarms: [Int64] = []
    public var scheduledUpcoming: [(alarmId: Int64, timeInMillis: Int64)] = []
    public var cancelledUpcoming: [Int64] = []
    public var stopRingingCount: Int = 0

    public init(
        canScheduleExactAlarmsFlag: Bool = true,
        canUseFullScreenIntentFlag: Bool = true
    ) {
        self.canScheduleExactAlarmsFlag = canScheduleExactAlarmsFlag
        self.canUseFullScreenIntentFlag = canUseFullScreenIntentFlag
    }

    public func setAlarm(alarmId: Int64, alarmTimeInMillis: Int64, isSnoozeAlarm: Bool) {
        setAlarmCalls.append((alarmId, alarmTimeInMillis, isSnoozeAlarm))
    }

    public func stopRinging() {
        stopRingingCount += 1
    }

    public func cancelAlarm(alarmId: Int64) {
        cancelledAlarms.append(alarmId)
    }

    public func scheduleUpcomingAlarmNotification(alarmId: Int64, upcomingAlarmNotificationTimeInMillis: Int64) {
        scheduledUpcoming.append((alarmId, upcomingAlarmNotificationTimeInMillis))
    }

    public func cancelUpcomingAlarmNotification(alarmId: Int64) {
        cancelledUpcoming.append(alarmId)
    }

    public func canScheduleExactAlarms() -> Bool {
        canScheduleExactAlarmsFlag
    }

    public func canUseFullScreenIntent() -> Bool {
        canUseFullScreenIntentFlag
    }
}

public final class MockAlarmNotifier: AlarmNotifier {
    public var upcomingNotifications: [(alarmId: Int64, hour: Int, minute: Int, isSnooze: Bool)] = []
    public var missedAlarmNotificationsCount: Int = 0
    public var emergencyDisabledNotificationsCount: Int = 0

    public init() {}

    public func showUpcomingAlarmNotification(
        alarmId: Int64,
        alarmHourOfDay: Int,
        alarmMinute: Int,
        isSnoozeAlarm: Bool
    ) {
        upcomingNotifications.append((alarmId, alarmHourOfDay, alarmMinute, isSnoozeAlarm))
    }

    public func notifyAboutMissedAlarm() {
        missedAlarmNotificationsCount += 1
    }

    public func notifyAboutEmergencyDisabledRepeatingAlarm() {
        emergencyDisabledNotificationsCount += 1
    }
}

public final class MockAlarmMuter: AlarmMuter {
    public var temporaryMuteCalls: [Int] = []
    public var emergencyTaskMuteCalls: Int = 0

    public init() {}

    public func muteTemporarily(durationInSeconds: Int) {
        temporaryMuteCalls.append(durationInSeconds)
    }

    public func muteForEmergencyTask() {
        emergencyTaskMuteCalls += 1
    }
}

// MARK: - AlarmSaveMarker extension no-op

extension AlarmSaveMarker {
    public static let shared = AlarmSaveMarker()
}
