// SPDX-License-Identifier: GPL-3.0-only
import Foundation

// MARK: - AlarmRepeatingScheduleWrapper <-> RepeatingMode Conversion

public extension AlarmRepeatingScheduleWrapper {
    func toRepeatingMode() -> Alarm.RepeatingMode {
        switch alarmRepeatingMode {
        case .onlyOnce:
            return .once
        case .monFri:
            return .days([.monday, .tuesday, .wednesday, .thursday, .friday])
        case .satSun:
            return .days([.saturday, .sunday])
        case .everyday:
            return .days(DayOfWeek.allCases)
        case .custom:
            return .days(alarmDaysOfWeek)
        }
    }
}

public func convertAlarmRepeatingMode(
    _ repeatingMode: Alarm.RepeatingMode
) -> AlarmRepeatingScheduleWrapper? {
    switch repeatingMode {
    case .once:
        return AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .onlyOnce)
    case .days(let days):
        let set = Set(days)
        if set.count == 2 && set == Set(DayOfWeek.weekend) {
            return AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .satSun)
        } else if set.count == 5 && set == Set(DayOfWeek.workWeek) {
            return AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .monFri)
        } else if set.count == 7 {
            return AlarmRepeatingScheduleWrapper(alarmRepeatingMode: .everyday)
        } else {
            let ordered = DayOfWeek.allCases.filter { set.contains($0) }
            return AlarmRepeatingScheduleWrapper(
                alarmRepeatingMode: .custom,
                alarmDaysOfWeek: ordered
            )
        }
    }
}

// MARK: - AlarmScheduleCalculator

public final class AlarmScheduleCalculator {
    private let clock: Clock

    public init(clock: Clock) {
        self.clock = clock
    }

    public func computeNextAlarmTimeInMillis(
        hourOfDay: Int,
        minute: Int,
        repeatingScheduleWrapper: AlarmRepeatingScheduleWrapper,
        onlyOnceAlarmDateInMillis: Int64
    ) -> Int64 {
        GetNextAlarmOccurrence.invoke(
            hourOfDay: hourOfDay,
            minute: minute,
            repeatingMode: repeatingScheduleWrapper.toRepeatingMode(),
            onlyOnceAlarmDateInMillis: onlyOnceAlarmDateInMillis,
            skipUntilTimeInMillis: nil,
            now: clock.now,
            calendar: clock.calendar
        ).epochMillis
    }

    public func resolveOnlyOnceAlarmDateInMillis(
        currentDateInMillis: Int64,
        hourOfDay: Int,
        minute: Int,
        isDateSticky: Bool
    ) -> Int64 {
        let now = clock.now
        let earliestDate = TimeFormatting.getEarliestOnlyOnceAlarmDate(
            hourOfDay: hourOfDay,
            minute: minute,
            now: now,
            calendar: clock.calendar
        )

        let chosenDate: Date
        if isDateSticky {
            chosenDate = earliestDate
        } else {
            let currentDay = clock.calendar.startOfDay(
                for: Date(epochMillis: currentDateInMillis)
            )
            chosenDate = currentDay < earliestDate ? earliestDate : currentDay
        }

        var comps = clock.calendar.dateComponents([.year, .month, .day], from: chosenDate)
        comps.hour = hourOfDay
        comps.minute = minute
        comps.second = 0
        comps.nanosecond = 0
        return (clock.calendar.date(from: comps) ?? chosenDate).epochMillis
    }
}

// MARK: - AlarmDraftMapper

public final class AlarmDraftMapper {
    private let alarmScheduleCalculator: AlarmScheduleCalculator
    private let clock: Clock

    public init(alarmScheduleCalculator: AlarmScheduleCalculator, clock: Clock) {
        self.alarmScheduleCalculator = alarmScheduleCalculator
        self.clock = clock
    }

    public func withNewAlarm(currentDraft: AlarmDraft) -> AlarmDraft {
        let dateTime = clock.now.addingTimeInterval(60)
        let comps = clock.calendar.dateComponents([.hour, .minute], from: dateTime)
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0
        let onlyOnceDate = alarmScheduleCalculator.resolveOnlyOnceAlarmDateInMillis(
            currentDateInMillis: 0,
            hourOfDay: hour,
            minute: minute,
            isDateSticky: true
        )

        var draft = currentDraft
        draft.alarmHourOfDay = hour
        draft.alarmMinute = minute
        draft.onlyOnceAlarmDateInMillis = onlyOnceDate
        draft.alarmRepeatingScheduleWrapper = AlarmRepeatingScheduleWrapper()
        return draft
    }

    public func withExistingAlarm(
        currentDraft: AlarmDraft,
        alarm: Alarm,
        alarmRepeatingScheduleWrapper: AlarmRepeatingScheduleWrapper,
        isSystemDefaultAlarmRingtoneAvailable: Bool
    ) -> AlarmDraft {
        let now = clock.now
        let earliestDate = TimeFormatting.getEarliestOnlyOnceAlarmDate(
            hourOfDay: alarm.alarmHourOfDay,
            minute: alarm.alarmMinute,
            now: now,
            calendar: clock.calendar
        )

        let isDateSticky: Bool
        let onlyOnceAlarmDateInMillis: Int64

        switch alarm.repeatingMode {
        case .once:
            let persistedDate = clock.calendar.startOfDay(
                for: Date(epochMillis: alarm.nextAlarmTimeInMillis)
            )
            isDateSticky = !(persistedDate > earliestDate)
            onlyOnceAlarmDateInMillis = alarmScheduleCalculator.resolveOnlyOnceAlarmDateInMillis(
                currentDateInMillis: alarm.nextAlarmTimeInMillis,
                hourOfDay: alarm.alarmHourOfDay,
                minute: alarm.alarmMinute,
                isDateSticky: isDateSticky
            )
        case .days:
            isDateSticky = true
            var comps = clock.calendar.dateComponents([.year, .month, .day], from: earliestDate)
            comps.hour = alarm.alarmHourOfDay
            comps.minute = alarm.alarmMinute
            comps.second = 0
            comps.nanosecond = 0
            onlyOnceAlarmDateInMillis = (clock.calendar.date(from: comps) ?? earliestDate).epochMillis
        }

        let savedRingtone: Alarm.Ringtone
        if alarm.ringtone == .systemDefault && !isSystemDefaultAlarmRingtoneAvailable {
            savedRingtone = .gentleGuitar
        } else {
            savedRingtone = alarm.ringtone
        }

        var draft = currentDraft
        draft.alarmHourOfDay = alarm.alarmHourOfDay
        draft.alarmMinute = alarm.alarmMinute
        draft.onlyOnceAlarmDateInMillis = onlyOnceAlarmDateInMillis
        draft.isOnlyOnceAlarmDateSticky = isDateSticky
        draft.alarmRepeatingScheduleWrapper = alarmRepeatingScheduleWrapper
        draft.snoozeNumberToDurationPair = AlarmDraft.SnoozePair(
            numberOfSnoozes: alarm.snoozeConfig.snoozeMode.numberOfSnoozes,
            durationInMinutes: alarm.snoozeConfig.snoozeMode.snoozeDurationInMinutes
        )
        draft.ringtone = savedRingtone
        draft.currentCustomAlarmRingtoneUri = alarm.customRingtoneUriString
        draft.alarmVolumePercentage = alarm.alarmVolumeMode.volumePercentage
        draft.vibrationIntensityPercentage = alarm.vibrationIntensityPercentage
        draft.isCodeEnabled = alarm.isUsingCode
        draft.currentlyAssignedCode = alarm.assignedCode.map {
            Code(codeId: $0.codeId, value: $0.value, name: $0.name)
        }
        draft.isOpenCodeLinkEnabled = alarm.isOpenCodeLinkEnabled
        draft.cancelLockDurationInMinutes = alarm.cancelLockDurationInMinutes
        draft.isEmergencyTaskEnabled = alarm.isEmergencyTaskEnabled
        draft.alarmLabel = alarm.alarmLabel
        draft.gentleWakeupDurationInSeconds = alarm.gentleWakeUpDurationInSeconds
        draft.temporaryMuteDurationInSeconds = alarm.temporaryMuteDurationInSeconds
        return draft
    }

    public func toAlarm(draft: AlarmDraft, alarmId: Int64) -> Alarm? {
        guard let hour = draft.alarmHourOfDay, let minute = draft.alarmMinute else {
            return nil
        }

        let nextTime = alarmScheduleCalculator.computeNextAlarmTimeInMillis(
            hourOfDay: hour,
            minute: minute,
            repeatingScheduleWrapper: draft.alarmRepeatingScheduleWrapper,
            onlyOnceAlarmDateInMillis: draft.onlyOnceAlarmDateInMillis
        )

        let chosenUiCode = draft.temporaryAssignedCode ?? draft.currentlyAssignedCode
        let domainCode = chosenUiCode.map {
            Code(codeId: $0.codeId, value: $0.value, name: $0.name)
        }

        let volumeMode: Alarm.AlarmVolumeMode
        if let volume = draft.alarmVolumePercentage {
            volumeMode = .custom(volumePercentage: volume)
        } else {
            volumeMode = .system
        }

        return Alarm(
            alarmId: alarmId,
            alarmHourOfDay: hour,
            alarmMinute: minute,
            isAlarmEnabled: true,
            isAlarmRunning: false,
            repeatingMode: draft.alarmRepeatingScheduleWrapper.toRepeatingMode(),
            nextAlarmTimeInMillis: nextTime,
            snoozeConfig: Alarm.SnoozeConfig(
                snoozeMode: Alarm.SnoozeMode(
                    numberOfSnoozes: draft.snoozeNumberToDurationPair.numberOfSnoozes,
                    snoozeDurationInMinutes: draft.snoozeNumberToDurationPair.durationInMinutes
                ),
                numberOfSnoozesLeft: draft.snoozeNumberToDurationPair.numberOfSnoozes,
                isAlarmSnoozed: false,
                nextSnoozedAlarmTimeInMillis: nil
            ),
            ringtone: draft.ringtone,
            customRingtoneUriString: draft.currentCustomAlarmRingtoneUri,
            alarmVolumeMode: volumeMode,
            vibrationIntensityPercentage: draft.vibrationIntensityPercentage,
            isUsingCode: draft.isCodeEnabled,
            assignedCode: domainCode,
            isOpenCodeLinkEnabled: draft.isOpenCodeLinkEnabled,
            cancelLockDurationInMinutes: draft.cancelLockDurationInMinutes,
            isEmergencyTaskEnabled: draft.isEmergencyTaskEnabled,
            alarmLabel: draft.alarmLabel,
            gentleWakeUpDurationInSeconds: draft.gentleWakeupDurationInSeconds,
            temporaryMuteDurationInSeconds: draft.temporaryMuteDurationInSeconds,
            skipAlarmUntilTimeInMillis: nil
        )
    }
}
