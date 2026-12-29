// SPDX-License-Identifier: GPL-3.0-only
import Foundation

// MARK: - Domain Constants

public enum AlarmConstants {
    public static let availableSnoozeNumbers: [Int] = [0, 1, 2, 3]
    public static let availableSnoozeDurationsInMinutes: [Int] = [2, 3, 5, 10, 15, 20]
    public static let defaultSnoozeNumberToDurationPair: (number: Int, duration: Int) = (3, 10)

    public static let disabledVibrationIntensityPercentage: Int = 0
    public static let maxVibrationIntensityPercentage: Int = 100
    public static let defaultVibrationIntensityPercentage: Int = maxVibrationIntensityPercentage

    public static let availableGentleWakeUpDurationsInSeconds: [Int] = [60, 30, 10, 0]
    public static let defaultGentleWakeUpDurationInSeconds: Int = 10

    public static let availableTemporaryMuteDurationsInSeconds: [Int] = [90, 60, 45, 30, 15, 0]
    public static let defaultTemporaryMuteDurationInSeconds: Int = 0
    public static let emergencyTaskAlarmMuteDurationInSeconds: Int = 10

    public static let availableCancelLockDurationsInMinutes: [Int] = [180, 120, 60, 30, 15, 0]
    public static let defaultCancelLockDurationInMinutes: Int = 60

    public static let whatsNewVersionCode: Int = 99
    public static let emergencyDefaultRequiredMatchesRange: [Int] = Array(0...100)
    public static let emergencyAvailableSliderRanges: [ClosedRange<Int>] = [0...50, 0...75, 0...100]
    public static let emergencyDefaultRequiredMatches: Int = 50
    public static let emergencyAvailableRequiredMatches: [Int] = [10, 25, 50, 75, 100, 250, 500, 1000]

    public static let currentBackupFormatVersion: Int = 1
    public static let backupFileExtension: String = "qralarmbackup"

    public static let databaseSchemaVersion: Int = 1
    public static let fallbackDefaultCodeValue: String = "QRAlarm-Default-Code"
}

public func areVibrationsEnabled(intensityPercentage: Int) -> Bool {
    intensityPercentage > AlarmConstants.disabledVibrationIntensityPercentage
}

// MARK: - Code

public struct Code: Equatable, Hashable, Codable, Identifiable, Sendable {
    public let codeId: Int64
    public let value: String
    public var name: String?

    public var id: Int64 { codeId }

    public init(codeId: Int64, value: String, name: String? = nil) {
        self.codeId = codeId
        self.value = value
        self.name = name
    }

    public var displayName: String {
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        return value
    }
}

// MARK: - Alarm

public struct Alarm: Equatable, Hashable, Codable, Identifiable, Sendable {
    public let alarmId: Int64
    public var alarmHourOfDay: Int
    public var alarmMinute: Int
    public var isAlarmEnabled: Bool
    public var isAlarmRunning: Bool
    public var repeatingMode: RepeatingMode
    public var nextAlarmTimeInMillis: Int64
    public var snoozeConfig: SnoozeConfig
    public var ringtone: Ringtone
    public var customRingtoneUriString: String?
    public var alarmVolumeMode: AlarmVolumeMode
    public var vibrationIntensityPercentage: Int
    public var isUsingCode: Bool
    public var assignedCode: Code?
    public var isOpenCodeLinkEnabled: Bool
    public var cancelLockDurationInMinutes: Int
    public var isEmergencyTaskEnabled: Bool
    public var alarmLabel: String?
    public var gentleWakeUpDurationInSeconds: Int
    public var temporaryMuteDurationInSeconds: Int
    public var skipAlarmUntilTimeInMillis: Int64?

    public var id: Int64 { alarmId }

    public init(
        alarmId: Int64,
        alarmHourOfDay: Int,
        alarmMinute: Int,
        isAlarmEnabled: Bool,
        isAlarmRunning: Bool,
        repeatingMode: RepeatingMode,
        nextAlarmTimeInMillis: Int64,
        snoozeConfig: SnoozeConfig,
        ringtone: Ringtone,
        customRingtoneUriString: String?,
        alarmVolumeMode: AlarmVolumeMode,
        vibrationIntensityPercentage: Int,
        isUsingCode: Bool,
        assignedCode: Code?,
        isOpenCodeLinkEnabled: Bool,
        cancelLockDurationInMinutes: Int,
        isEmergencyTaskEnabled: Bool,
        alarmLabel: String?,
        gentleWakeUpDurationInSeconds: Int,
        temporaryMuteDurationInSeconds: Int,
        skipAlarmUntilTimeInMillis: Int64?
    ) {
        self.alarmId = alarmId
        self.alarmHourOfDay = alarmHourOfDay
        self.alarmMinute = alarmMinute
        self.isAlarmEnabled = isAlarmEnabled
        self.isAlarmRunning = isAlarmRunning
        self.repeatingMode = repeatingMode
        self.nextAlarmTimeInMillis = nextAlarmTimeInMillis
        self.snoozeConfig = snoozeConfig
        self.ringtone = ringtone
        self.customRingtoneUriString = customRingtoneUriString
        self.alarmVolumeMode = alarmVolumeMode
        self.vibrationIntensityPercentage = vibrationIntensityPercentage
        self.isUsingCode = isUsingCode
        self.assignedCode = assignedCode
        self.isOpenCodeLinkEnabled = isOpenCodeLinkEnabled
        self.cancelLockDurationInMinutes = cancelLockDurationInMinutes
        self.isEmergencyTaskEnabled = isEmergencyTaskEnabled
        self.alarmLabel = alarmLabel
        self.gentleWakeUpDurationInSeconds = gentleWakeUpDurationInSeconds
        self.temporaryMuteDurationInSeconds = temporaryMuteDurationInSeconds
        self.skipAlarmUntilTimeInMillis = skipAlarmUntilTimeInMillis
    }

    public enum RepeatingMode: Equatable, Hashable, Codable, Sendable {
        case once
        case days([DayOfWeek])

        public var repeatingDays: [DayOfWeek]? {
            switch self {
            case .once: return nil
            case .days(let days): return days
            }
        }

        public var isRepeating: Bool {
            if case .days = self { return true }
            return false
        }
    }

    public struct SnoozeConfig: Equatable, Hashable, Codable, Sendable {
        public var snoozeMode: SnoozeMode
        public var numberOfSnoozesLeft: Int
        public var isAlarmSnoozed: Bool
        public var nextSnoozedAlarmTimeInMillis: Int64?

        public init(
            snoozeMode: SnoozeMode,
            numberOfSnoozesLeft: Int,
            isAlarmSnoozed: Bool,
            nextSnoozedAlarmTimeInMillis: Int64?
        ) {
            self.snoozeMode = snoozeMode
            self.numberOfSnoozesLeft = numberOfSnoozesLeft
            self.isAlarmSnoozed = isAlarmSnoozed
            self.nextSnoozedAlarmTimeInMillis = nextSnoozedAlarmTimeInMillis
        }
    }

    public struct SnoozeMode: Equatable, Hashable, Codable, Sendable {
        public var numberOfSnoozes: Int
        public var snoozeDurationInMinutes: Int

        public init(numberOfSnoozes: Int, snoozeDurationInMinutes: Int) {
            self.numberOfSnoozes = numberOfSnoozes
            self.snoozeDurationInMinutes = snoozeDurationInMinutes
        }
    }

    public enum Ringtone: String, CaseIterable, Codable, Hashable, Sendable {
        case gentleGuitar = "GENTLE_GUITAR"
        case kalimba = "KALIMBA"
        case classicAlarm = "CLASSIC_ALARM"
        case alarmClock = "ALARM_CLOCK"
        case rooster = "ROOSTER"
        case airHorn = "AIR_HORN"
        case systemDefault = "SYSTEM_DEFAULT"
        case customSound = "CUSTOM_SOUND"

        public var displayTitle: String {
            switch self {
            case .gentleGuitar: return "Gentle guitar"
            case .kalimba: return "Kalimba"
            case .classicAlarm: return "Classic alarm"
            case .alarmClock: return "Alarm clock"
            case .rooster: return "Rooster"
            case .airHorn: return "Air horn"
            case .systemDefault: return "System default ringtone"
            case .customSound: return "Custom sound"
            }
        }

        public var symbolName: String {
            switch self {
            case .gentleGuitar: return "guitars"
            case .kalimba: return "music.note"
            case .classicAlarm: return "alarm"
            case .alarmClock: return "clock"
            case .rooster: return "sunrise"
            case .airHorn: return "megaphone"
            case .systemDefault: return "iphone.ringing"
            case .customSound: return "folder.badge.plus"
            }
        }
    }

    public enum AlarmVolumeMode: Equatable, Hashable, Codable, Sendable {
        case system
        case custom(volumePercentage: Int)

        public var volumePercentage: Int? {
            if case .custom(let percentage) = self {
                return percentage
            }
            return nil
        }
    }

    public var isSnoozeAvailable: Bool {
        snoozeConfig.numberOfSnoozesLeft > 0 && !snoozeConfig.isAlarmSnoozed
    }

    public var contentHash: Int {
        var hasher = Hasher()
        hasher.combine(alarmId)
        hasher.combine(alarmHourOfDay)
        hasher.combine(alarmMinute)
        hasher.combine(isAlarmEnabled)
        hasher.combine(isAlarmRunning)
        hasher.combine(nextAlarmTimeInMillis)
        hasher.combine(snoozeConfig)
        hasher.combine(ringtone)
        hasher.combine(alarmLabel)
        return hasher.finalize()
    }

    public func isSkippingNextAlarm(nowMillis: Int64) -> Bool {
        guard let skipUntil = skipAlarmUntilTimeInMillis else { return false }
        return skipUntil > nowMillis
    }
}

// MARK: - Alarm Draft

public struct AlarmDraft: Equatable, Hashable, Codable, Sendable {
    public var alarmHourOfDay: Int?
    public var alarmMinute: Int?
    public var onlyOnceAlarmDateInMillis: Int64
    public var isOnlyOnceAlarmDateSticky: Bool
    public var alarmRepeatingScheduleWrapper: AlarmRepeatingScheduleWrapper
    public var snoozeNumberToDurationPair: SnoozePair
    public var ringtone: Alarm.Ringtone
    public var currentCustomAlarmRingtoneUri: String?
    public var temporaryCustomAlarmRingtoneUri: String?
    public var alarmVolumePercentage: Int?
    public var vibrationIntensityPercentage: Int
    public var isCodeEnabled: Bool
    public var currentlyAssignedCode: Code?
    public var temporaryAssignedCode: Code?
    public var isOpenCodeLinkEnabled: Bool
    public var cancelLockDurationInMinutes: Int
    public var isEmergencyTaskEnabled: Bool
    public var alarmLabel: String?
    public var gentleWakeupDurationInSeconds: Int
    public var temporaryMuteDurationInSeconds: Int

    public struct SnoozePair: Equatable, Hashable, Codable, Sendable {
        public var numberOfSnoozes: Int
        public var durationInMinutes: Int

        public init(numberOfSnoozes: Int, durationInMinutes: Int) {
            self.numberOfSnoozes = numberOfSnoozes
            self.durationInMinutes = durationInMinutes
        }
    }

    public init(
        alarmHourOfDay: Int? = nil,
        alarmMinute: Int? = nil,
        onlyOnceAlarmDateInMillis: Int64 = 0,
        isOnlyOnceAlarmDateSticky: Bool = true,
        alarmRepeatingScheduleWrapper: AlarmRepeatingScheduleWrapper = AlarmRepeatingScheduleWrapper(),
        snoozeNumberToDurationPair: SnoozePair = SnoozePair(
            numberOfSnoozes: AlarmConstants.defaultSnoozeNumberToDurationPair.number,
            durationInMinutes: AlarmConstants.defaultSnoozeNumberToDurationPair.duration
        ),
        ringtone: Alarm.Ringtone = .gentleGuitar,
        currentCustomAlarmRingtoneUri: String? = nil,
        temporaryCustomAlarmRingtoneUri: String? = nil,
        alarmVolumePercentage: Int? = nil,
        vibrationIntensityPercentage: Int = AlarmConstants.defaultVibrationIntensityPercentage,
        isCodeEnabled: Bool = true,
        currentlyAssignedCode: Code? = nil,
        temporaryAssignedCode: Code? = nil,
        isOpenCodeLinkEnabled: Bool = false,
        cancelLockDurationInMinutes: Int = AlarmConstants.defaultCancelLockDurationInMinutes,
        isEmergencyTaskEnabled: Bool = true,
        alarmLabel: String? = nil,
        gentleWakeupDurationInSeconds: Int = AlarmConstants.defaultGentleWakeUpDurationInSeconds,
        temporaryMuteDurationInSeconds: Int = AlarmConstants.defaultTemporaryMuteDurationInSeconds
    ) {
        self.alarmHourOfDay = alarmHourOfDay
        self.alarmMinute = alarmMinute
        self.onlyOnceAlarmDateInMillis = onlyOnceAlarmDateInMillis
        self.isOnlyOnceAlarmDateSticky = isOnlyOnceAlarmDateSticky
        self.alarmRepeatingScheduleWrapper = alarmRepeatingScheduleWrapper
        self.snoozeNumberToDurationPair = snoozeNumberToDurationPair
        self.ringtone = ringtone
        self.currentCustomAlarmRingtoneUri = currentCustomAlarmRingtoneUri
        self.temporaryCustomAlarmRingtoneUri = temporaryCustomAlarmRingtoneUri
        self.alarmVolumePercentage = alarmVolumePercentage
        self.vibrationIntensityPercentage = vibrationIntensityPercentage
        self.isCodeEnabled = isCodeEnabled
        self.currentlyAssignedCode = currentlyAssignedCode
        self.temporaryAssignedCode = temporaryAssignedCode
        self.isOpenCodeLinkEnabled = isOpenCodeLinkEnabled
        self.cancelLockDurationInMinutes = cancelLockDurationInMinutes
        self.isEmergencyTaskEnabled = isEmergencyTaskEnabled
        self.alarmLabel = alarmLabel
        self.gentleWakeupDurationInSeconds = gentleWakeupDurationInSeconds
        self.temporaryMuteDurationInSeconds = temporaryMuteDurationInSeconds
    }
}

// MARK: - User Models

public enum Theme: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case `default` = "default"
    case dynamic = "dynamic"

    public var displayTitle: String {
        switch self {
        case .default: return "Default"
        case .dynamic: return "Dynamic"
        }
    }
}

public enum OptimizationGuideState: String, Codable, Equatable, Hashable, Sendable {
    case none = "NONE"
    case shouldBeSeen = "SHOULD_BE_SEEN"
    case hasBeenSeen = "HAS_BEEN_SEEN"
}

public struct AppInfo: Equatable, Codable, Sendable {
    public let applicationId: String
    public let versionCode: Int
    public let versionName: String

    public init(
        applicationId: String = "com.maureranton.qralarm",
        versionCode: Int = 99,
        versionName: String = "2.11.10"
    ) {
        self.applicationId = applicationId
        self.versionCode = versionCode
        self.versionName = versionName
    }
}

// MARK: - Backup Domain Models

public enum BackupConstants {
    public static let currentBackupFormatVersion: Int = 1
    public static let backupFileExtension: String = "qralarmbackup"
    public static let backupFlavor: String = "master"
}

public struct BackupBundle: Equatable, Codable, Sendable {
    public var alarms: [BackupAlarm]
    public var codes: [BackupCode]
    public var preferences: BackupPreferences

    public init(
        alarms: [BackupAlarm],
        codes: [BackupCode],
        preferences: BackupPreferences
    ) {
        self.alarms = alarms
        self.codes = codes
        self.preferences = preferences
    }
}

public struct BackupMetadata: Equatable, Codable, Sendable {
    public var backupFormatVersion: Int
    public var createdAtEpochMillis: Int64
    public var applicationId: String
    public var flavor: String
    public var versionCode: Int
    public var versionName: String
    public var databaseSchemaVersion: Int

    public init(
        backupFormatVersion: Int = BackupConstants.currentBackupFormatVersion,
        createdAtEpochMillis: Int64,
        applicationId: String,
        flavor: String = BackupConstants.backupFlavor,
        versionCode: Int,
        versionName: String,
        databaseSchemaVersion: Int = AlarmConstants.databaseSchemaVersion
    ) {
        self.backupFormatVersion = backupFormatVersion
        self.createdAtEpochMillis = createdAtEpochMillis
        self.applicationId = applicationId
        self.flavor = flavor
        self.versionCode = versionCode
        self.versionName = versionName
        self.databaseSchemaVersion = databaseSchemaVersion
    }
}

public struct BackupAlarm: Equatable, Codable, Sendable {
    public var alarmId: Int64
    public var alarmHourOfDay: Int
    public var alarmMinute: Int
    public var nextAlarmTimeInMillis: Int64
    public var repeatingAlarmDays: String?
    public var numberOfSnoozes: Int
    public var snoozeDurationInMinutes: Int
    public var ringtone: String
    public var hasCustomRingtoneFile: Bool
    public var alarmVolumePercentage: Int
    public var vibrationIntensityPercentage: Int
    public var isUsingCode: Bool
    public var assignedCodeId: Int64?
    public var isOpenCodeLinkEnabled: Bool
    public var cancelLockDurationInMinutes: Int
    public var isEmergencyTaskEnabled: Bool
    public var alarmLabel: String?
    public var gentleWakeUpDurationInSeconds: Int
    public var temporaryMuteDurationInSeconds: Int

    public init(
        alarmId: Int64,
        alarmHourOfDay: Int,
        alarmMinute: Int,
        nextAlarmTimeInMillis: Int64,
        repeatingAlarmDays: String?,
        numberOfSnoozes: Int,
        snoozeDurationInMinutes: Int,
        ringtone: String,
        hasCustomRingtoneFile: Bool,
        alarmVolumePercentage: Int,
        vibrationIntensityPercentage: Int,
        isUsingCode: Bool,
        assignedCodeId: Int64?,
        isOpenCodeLinkEnabled: Bool,
        cancelLockDurationInMinutes: Int,
        isEmergencyTaskEnabled: Bool,
        alarmLabel: String?,
        gentleWakeUpDurationInSeconds: Int,
        temporaryMuteDurationInSeconds: Int
    ) {
        self.alarmId = alarmId
        self.alarmHourOfDay = alarmHourOfDay
        self.alarmMinute = alarmMinute
        self.nextAlarmTimeInMillis = nextAlarmTimeInMillis
        self.repeatingAlarmDays = repeatingAlarmDays
        self.numberOfSnoozes = numberOfSnoozes
        self.snoozeDurationInMinutes = snoozeDurationInMinutes
        self.ringtone = ringtone
        self.hasCustomRingtoneFile = hasCustomRingtoneFile
        self.alarmVolumePercentage = alarmVolumePercentage
        self.vibrationIntensityPercentage = vibrationIntensityPercentage
        self.isUsingCode = isUsingCode
        self.assignedCodeId = assignedCodeId
        self.isOpenCodeLinkEnabled = isOpenCodeLinkEnabled
        self.cancelLockDurationInMinutes = cancelLockDurationInMinutes
        self.isEmergencyTaskEnabled = isEmergencyTaskEnabled
        self.alarmLabel = alarmLabel
        self.gentleWakeUpDurationInSeconds = gentleWakeUpDurationInSeconds
        self.temporaryMuteDurationInSeconds = temporaryMuteDurationInSeconds
    }
}

public struct BackupCode: Equatable, Codable, Sendable {
    public var codeId: Int64
    public var value: String
    public var name: String?

    public init(codeId: Int64, value: String, name: String?) {
        self.codeId = codeId
        self.value = value
        self.name = name
    }
}

public struct BackupPreferences: Equatable, Codable, Sendable {
    public var defaultAlarmCodeId: Int64?
    public var emergencySliderRange: ClosedRange<Int>?
    public var emergencyRequiredMatches: Int?
    public var emergencyDisableRepeatingAlarms: Bool?
    public var theme: Theme?

    public init(
        defaultAlarmCodeId: Int64? = nil,
        emergencySliderRange: ClosedRange<Int>? = nil,
        emergencyRequiredMatches: Int? = nil,
        emergencyDisableRepeatingAlarms: Bool? = nil,
        theme: Theme? = nil
    ) {
        self.defaultAlarmCodeId = defaultAlarmCodeId
        self.emergencySliderRange = emergencySliderRange
        self.emergencyRequiredMatches = emergencyRequiredMatches
        self.emergencyDisableRepeatingAlarms = emergencyDisableRepeatingAlarms
        self.theme = theme
    }
}

public enum BackupError: DomainError, Equatable, Sendable {
    case notAQRAlarmBackup
    case unsupportedFormatVersion(fileFormatVersion: Int, supportedFormatVersion: Int)
    case ioFailure
}

public enum BackupFormatException: Error, Equatable, Sendable {
    case notAQRAlarmBackup
    case unsupportedFormatVersion(fileFormatVersion: Int)
}

// MARK: - Storage Entities

public struct AlarmEntity: Equatable, Codable, Sendable {
    public var alarmId: Int64
    public var alarmHourOfDay: Int
    public var alarmMinute: Int
    public var isAlarmEnabled: Bool
    public var isAlarmRunning: Bool
    public var nextAlarmTimeInMillis: Int64
    public var repeatingAlarmDays: String?
    public var numberOfSnoozes: Int
    public var snoozeDurationInMinutes: Int
    public var numberOfSnoozesLeft: Int
    public var isAlarmSnoozed: Bool
    public var nextSnoozedAlarmTimeInMillis: Int64?
    public var ringtone: String
    public var customRingtoneUriString: String?
    public var alarmVolumePercentage: Int
    public var vibrationIntensityPercentage: Int
    public var isUsingCode: Bool
    public var assignedCodeId: Int64?
    public var isOpenCodeLinkEnabled: Bool
    public var cancelLockDurationInMinutes: Int
    public var isEmergencyTaskEnabled: Bool
    public var alarmLabel: String?
    public var gentleWakeUpDurationInSeconds: Int
    public var temporaryMuteDurationInSeconds: Int
    public var skipAlarmUntilTimeInMillis: Int64?

    public init(
        alarmId: Int64 = 0,
        alarmHourOfDay: Int,
        alarmMinute: Int,
        isAlarmEnabled: Bool,
        isAlarmRunning: Bool,
        nextAlarmTimeInMillis: Int64,
        repeatingAlarmDays: String?,
        numberOfSnoozes: Int,
        snoozeDurationInMinutes: Int,
        numberOfSnoozesLeft: Int,
        isAlarmSnoozed: Bool,
        nextSnoozedAlarmTimeInMillis: Int64?,
        ringtone: String,
        customRingtoneUriString: String?,
        alarmVolumePercentage: Int,
        vibrationIntensityPercentage: Int,
        isUsingCode: Bool,
        assignedCodeId: Int64?,
        isOpenCodeLinkEnabled: Bool,
        cancelLockDurationInMinutes: Int,
        isEmergencyTaskEnabled: Bool,
        alarmLabel: String?,
        gentleWakeUpDurationInSeconds: Int,
        temporaryMuteDurationInSeconds: Int,
        skipAlarmUntilTimeInMillis: Int64?
    ) {
        self.alarmId = alarmId
        self.alarmHourOfDay = alarmHourOfDay
        self.alarmMinute = alarmMinute
        self.isAlarmEnabled = isAlarmEnabled
        self.isAlarmRunning = isAlarmRunning
        self.nextAlarmTimeInMillis = nextAlarmTimeInMillis
        self.repeatingAlarmDays = repeatingAlarmDays
        self.numberOfSnoozes = numberOfSnoozes
        self.snoozeDurationInMinutes = snoozeDurationInMinutes
        self.numberOfSnoozesLeft = numberOfSnoozesLeft
        self.isAlarmSnoozed = isAlarmSnoozed
        self.nextSnoozedAlarmTimeInMillis = nextSnoozedAlarmTimeInMillis
        self.ringtone = ringtone
        self.customRingtoneUriString = customRingtoneUriString
        self.alarmVolumePercentage = alarmVolumePercentage
        self.vibrationIntensityPercentage = vibrationIntensityPercentage
        self.isUsingCode = isUsingCode
        self.assignedCodeId = assignedCodeId
        self.isOpenCodeLinkEnabled = isOpenCodeLinkEnabled
        self.cancelLockDurationInMinutes = cancelLockDurationInMinutes
        self.isEmergencyTaskEnabled = isEmergencyTaskEnabled
        self.alarmLabel = alarmLabel
        self.gentleWakeUpDurationInSeconds = gentleWakeUpDurationInSeconds
        self.temporaryMuteDurationInSeconds = temporaryMuteDurationInSeconds
        self.skipAlarmUntilTimeInMillis = skipAlarmUntilTimeInMillis
    }
}

public struct CodeEntity: Equatable, Codable, Sendable {
    public var codeId: Int64
    public var value: String
    public var name: String?

    public init(codeId: Int64 = 0, value: String, name: String? = nil) {
        self.codeId = codeId
        self.value = value
        self.name = name
    }
}
