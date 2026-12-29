// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine

// MARK: - Widget Snapshot Models (Mirrors features/widget/QRAlarmWidget.kt & WidgetStyle.kt)

public enum UpcomingAlarmSlotLabel: String, Equatable, Codable, Sendable {
    case none = "None"
    case nextAlarm = "Next alarm"
    case today = "Today"
    case tomorrow = "Tomorrow"
    case tapToAdd = "Tap to add one"
}

public struct UpcomingAlarmWidgetSnapshot: Equatable, Codable, Sendable {
    public var title: String
    public var timeText: String
    public var labelText: String?
    public var dayBadgeText: String
    public var slot: UpcomingAlarmSlotLabel
    public var alarmId: Int64?
    public var isSnoozed: Bool
    public var updatedAtMillis: Int64

    public init(
        title: String = "Next alarm",
        timeText: String = "--:--",
        labelText: String? = nil,
        dayBadgeText: String = "Tap to add one",
        slot: UpcomingAlarmSlotLabel = .none,
        alarmId: Int64? = nil,
        isSnoozed: Bool = false,
        updatedAtMillis: Int64 = 0
    ) {
        self.title = title
        self.timeText = timeText
        self.labelText = labelText
        self.dayBadgeText = dayBadgeText
        self.slot = slot
        self.alarmId = alarmId
        self.isSnoozed = isSnoozed
        self.updatedAtMillis = updatedAtMillis
    }
}

/// Computes and persists the home-screen widget snapshot from the next scheduled alarm.
public final class QRAlarmWidgetUpdater {
    private let getNextAlarm: GetNextAlarm
    private let clock: Clock
    private let snapshotStoreURL: URL?

    public let snapshotBox = ObservableBox(UpcomingAlarmWidgetSnapshot())

    public init(
        getNextAlarm: GetNextAlarm,
        clock: Clock,
        snapshotStoreURL: URL? = nil
    ) {
        self.getNextAlarm = getNextAlarm
        self.clock = clock
        self.snapshotStoreURL = snapshotStoreURL
        refresh()
    }

    public func refresh() {
        let next = getNextAlarm.invoke()
        let snapshot = Self.buildSnapshot(
            nextAlarm: next,
            now: clock.now,
            timeZone: clock.timeZone,
            nowMillis: clock.millis()
        )
        snapshotBox.value = snapshot
        persistSnapshot(snapshot)
    }

    public static func buildSnapshot(
        nextAlarm: GetNextAlarm.NextAlarm?,
        now: Date,
        timeZone: TimeZone,
        nowMillis: Int64
    ) -> UpcomingAlarmWidgetSnapshot {
        guard let nextAlarm else {
            return UpcomingAlarmWidgetSnapshot(updatedAtMillis: nowMillis)
        }

        let alarmTimeMillis: Int64
        let alarmId: Int64?
        let label: String?
        let isSnoozed: Bool

        switch nextAlarm {
        case .regular(let time, let alarm):
            alarmTimeMillis = time
            alarmId = alarm.alarmId
            label = alarm.alarmLabel
            isSnoozed = false
        case .snoozed(let time):
            alarmTimeMillis = time
            alarmId = nil
            label = "Snoozed"
            isSnoozed = true
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let alarmDate = Date(epochMillis: alarmTimeMillis)

        let timeText = TimeFormatting.getTimeString(
            timeInMillis: alarmTimeMillis,
            is24HourFormat: true,
            timeZone: timeZone
        )

        let dayBadge: String
        if calendar.isDate(alarmDate, inSameDayAs: now) {
            dayBadge = "Today"
        } else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
                  calendar.isDate(alarmDate, inSameDayAs: tomorrow) {
            dayBadge = "Tomorrow"
        } else {
            let formatter = DateFormatter()
            formatter.timeZone = timeZone
            formatter.dateFormat = "EEE, MMM d"
            dayBadge = formatter.string(from: alarmDate)
        }

        return UpcomingAlarmWidgetSnapshot(
            title: isSnoozed ? "Snoozed alarm" : "Next alarm",
            timeText: timeText,
            labelText: label,
            dayBadgeText: dayBadge,
            slot: .nextAlarm,
            alarmId: alarmId,
            isSnoozed: isSnoozed,
            updatedAtMillis: nowMillis
        )
    }

    private func persistSnapshot(_ snapshot: UpcomingAlarmWidgetSnapshot) {
        guard let url = snapshotStoreURL else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(snapshot) {
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? data.write(to: url, options: .atomic)
        }
    }

    public func readPersistedSnapshot() -> UpcomingAlarmWidgetSnapshot? {
        guard let url = snapshotStoreURL,
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JSONDecoder().decode(UpcomingAlarmWidgetSnapshot.self, from: data)
    }
}
