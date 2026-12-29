// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import UserNotifications
import Combine

// MARK: - Notification Action Router

public enum AlarmNotificationAction: Equatable, Sendable {
    case openAlarm(alarmId: Int64, isSnoozeAlarm: Bool)
    case stopAlarm(alarmId: Int64, isSnoozeAlarm: Bool)
    case snoozeAlarm(alarmId: Int64)
    case unknown
}

public enum AlarmNotificationPayloadParser {
    public static let stopActionIdentifier = "QRALARM_STOP"
    public static let snoozeActionIdentifier = "QRALARM_SNOOZE"
    public static let categoryIdentifier = "QRALARM_ALARM"

    public static func parse(
        actionIdentifier: String,
        userInfo: [AnyHashable: Any]
    ) -> AlarmNotificationAction {
        guard let alarmId = extractAlarmId(from: userInfo) else {
            return .unknown
        }
        let isSnooze = (userInfo["isSnoozeAlarm"] as? Bool) ?? false

        switch actionIdentifier {
        case stopActionIdentifier:
            return .stopAlarm(alarmId: alarmId, isSnoozeAlarm: isSnooze)
        case snoozeActionIdentifier:
            return .snoozeAlarm(alarmId: alarmId)
        default:
            return .openAlarm(alarmId: alarmId, isSnoozeAlarm: isSnooze)
        }
    }

    public static func extractAlarmId(from userInfo: [AnyHashable: Any]) -> Int64? {
        if let id = userInfo["alarmId"] as? Int64 {
            return id
        }
        if let num = userInfo["alarmId"] as? NSNumber {
            return num.int64Value
        }
        if let str = userInfo["alarmId"] as? String {
            return Int64(str)
        }
        return nil
    }
}

// MARK: - Alarm Scheduling Coordinator (Coordinates Ring, Snooze, Dismiss & App Lifecycle)

public enum AlarmDeliveryRoute: Equatable, Sendable {
    case none
    case presentRinging(alarmId: Int64, isSnoozeAlarm: Bool)
    case presentSnoozedOverlay(alarmId: Int64)
    case stopEarly(alarmId: Int64)
    case completedSnooze(alarmId: Int64)
    case completedDismiss(alarmId: Int64)
    case completedEmergencyDismiss(alarmId: Int64, repeatingDisabled: Bool)
}

public final class AlarmSchedulingCoordinator {
    private let alarmsRepository: AlarmsRepository
    private let alarmScheduler: AlarmScheduler
    private let alarmRingingState: AlarmServiceRingingState
    private let startAlarmRinging: StartAlarmRinging
    private let stopAlarmRinging: StopAlarmRinging
    private let handleEarlyStoppedAlarm: HandleEarlyStoppedAlarm
    private let snoozeAlarm: SnoozeAlarm
    private let dismissAlarm: DismissAlarm
    private let rescheduleAlarms: RescheduleAlarms
    private let deliveryValidator: AlarmDeliveryValidator
    private let clock: Clock

    public let routeBox = ObservableBox<AlarmDeliveryRoute>(.none)
    public var onRoute: ((AlarmDeliveryRoute) -> Void)?

    private var activeRingingAlarmId: Int64?
    private var isInForeground: Bool = true

    public var activeAlarmId: Int64? { activeRingingAlarmId }

    public init(
        alarmsRepository: AlarmsRepository,
        alarmScheduler: AlarmScheduler,
        alarmRingingState: AlarmServiceRingingState,
        startAlarmRinging: StartAlarmRinging,
        stopAlarmRinging: StopAlarmRinging,
        handleEarlyStoppedAlarm: HandleEarlyStoppedAlarm,
        snoozeAlarm: SnoozeAlarm,
        dismissAlarm: DismissAlarm,
        rescheduleAlarms: RescheduleAlarms,
        deliveryValidator: AlarmDeliveryValidator,
        clock: Clock
    ) {
        self.alarmsRepository = alarmsRepository
        self.alarmScheduler = alarmScheduler
        self.alarmRingingState = alarmRingingState
        self.startAlarmRinging = startAlarmRinging
        self.stopAlarmRinging = stopAlarmRinging
        self.handleEarlyStoppedAlarm = handleEarlyStoppedAlarm
        self.snoozeAlarm = snoozeAlarm
        self.dismissAlarm = dismissAlarm
        self.rescheduleAlarms = rescheduleAlarms
        self.deliveryValidator = deliveryValidator
        self.clock = clock
    }

    // MARK: - App Lifecycle Transitions

    public func applicationDidBecomeActive() {
        isInForeground = true
        rescheduleAlarms.invoke(rescheduleAlarmsIfMissedByFiveMinutes: true)
        checkForActiveOrDueAlarm()
    }

    public func applicationWillResignActive() {
        isInForeground = false
    }

    public func applicationDidEnterBackground() {
        isInForeground = false
    }

    public func applicationWillEnterForeground() {
        rescheduleAlarms.invoke(rescheduleAlarmsIfMissedByFiveMinutes: true)
        checkForActiveOrDueAlarm()
    }

    // MARK: - Alarm Delivery Handling

    @discardableResult
    public func handleAlarmDelivery(alarmId: Int64, isSnoozeAlarm: Bool?) -> AlarmDeliveryRoute {
        guard let alarm = alarmsRepository.getAlarm(alarmId: alarmId) else {
            emitRoute(.stopEarly(alarmId: alarmId))
            return .stopEarly(alarmId: alarmId)
        }

        let verdict = deliveryValidator.validate(alarm: alarm, isSnoozeAlarm: isSnoozeAlarm)
        switch verdict {
        case .stopEarly:
            handleEarlyStoppedAlarm.invoke(alarmId: alarmId)
            emitRoute(.stopEarly(alarmId: alarmId))
            return .stopEarly(alarmId: alarmId)

        case .ring(let waitMillis):
            if waitMillis > 0 && !isSnoozeAlarm.isNilOrFalse {
                // Schedule delayed start when launched slightly early.
                let delay = TimeInterval(waitMillis) / 1000.0
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    self?.beginRinging(alarmId: alarmId, isSnoozeAlarm: isSnoozeAlarm)
                }
            } else {
                beginRinging(alarmId: alarmId, isSnoozeAlarm: isSnoozeAlarm)
            }
            return .presentRinging(alarmId: alarmId, isSnoozeAlarm: isSnoozeAlarm ?? false)
        }
    }

    private func beginRinging(alarmId: Int64, isSnoozeAlarm: Bool?) {
        activeRingingAlarmId = alarmId
        alarmRingingState.onRingingStarted()
        startAlarmRinging.invoke(alarmId: alarmId, isSnoozeAlarm: isSnoozeAlarm)
        emitRoute(.presentRinging(alarmId: alarmId, isSnoozeAlarm: isSnoozeAlarm ?? false))
    }

    public func handleSnooze(alarmId: Int64) {
        let result = snoozeAlarm.invoke(
            alarmId: alarmId,
            isReschedulingCurrentOrMissedSnooze: false
        )
        switch result {
        case .snoozed:
            stopActiveRinging(clearRunningFlag: true)
            emitRoute(.completedSnooze(alarmId: alarmId))
        case .notAvailable:
            break
        }
    }

    public func handleDismiss(alarmId: Int64, reason: DismissAlarm.Reason) {
        let result = dismissAlarm.invoke(alarmId: alarmId, reason: reason)
        stopActiveRinging(clearRunningFlag: true)
        switch reason {
        case .emergencyTaskCompleted:
            emitRoute(.completedEmergencyDismiss(
                alarmId: alarmId,
                repeatingDisabled: result == .repeatingAlarmDisabled
            ))
        default:
            emitRoute(.completedDismiss(alarmId: alarmId))
        }
    }

    public func stopActiveRinging(clearRunningFlag: Bool) {
        if let alarmId = activeRingingAlarmId {
            if clearRunningFlag {
                stopAlarmRinging.invoke(alarmId: alarmId)
            } else {
                alarmScheduler.stopRinging()
            }
        }
        activeRingingAlarmId = nil
        alarmRingingState.onRingingStopped()
    }

    public func handleNotificationAction(_ action: AlarmNotificationAction) {
        switch action {
        case .openAlarm(let alarmId, let isSnoozeAlarm):
            emitRoute(.presentRinging(alarmId: alarmId, isSnoozeAlarm: isSnoozeAlarm))
        case .stopAlarm(let alarmId, let isSnooze):
            handleDismiss(
                alarmId: alarmId,
                reason: isSnooze ? .stoppedWithoutCode : .stoppedWithoutCode
            )
        case .snoozeAlarm(let alarmId):
            handleSnooze(alarmId: alarmId)
        case .unknown:
            break
        }
    }

    /// Scans repository for any alarm currently marked running or snoozed when app returns to foreground.
    @discardableResult
    public func checkForActiveOrDueAlarm() -> AlarmDeliveryRoute {
        let alarms = alarmsRepository.getAllAlarms()
        let nowMillis = clock.millis()

        if let running = alarms.first(where: { $0.isAlarmRunning }) {
            activeRingingAlarmId = running.alarmId
            alarmRingingState.onRingingStarted()
            emitRoute(.presentRinging(alarmId: running.alarmId, isSnoozeAlarm: false))
            return .presentRinging(alarmId: running.alarmId, isSnoozeAlarm: false)
        }

        if let snoozed = alarms.first(where: { $0.snoozeConfig.isAlarmSnoozed }) {
            if let snoozedTime = snoozed.snoozeConfig.nextSnoozedAlarmTimeInMillis,
               snoozedTime <= nowMillis {
                return handleAlarmDelivery(alarmId: snoozed.alarmId, isSnoozeAlarm: true)
            }
            emitRoute(.presentSnoozedOverlay(alarmId: snoozed.alarmId))
            return .presentSnoozedOverlay(alarmId: snoozed.alarmId)
        }

        return .none
    }

    private func emitRoute(_ route: AlarmDeliveryRoute) {
        routeBox.value = route
        onRoute?(route)
    }
}

private extension Optional where Wrapped == Bool {
    var isNilOrFalse: Bool {
        self != true
    }
}
