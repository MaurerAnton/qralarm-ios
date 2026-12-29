// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Compression

// MARK: - Backup DTOs

public struct IntRangeDto: Codable, Equatable, Sendable {
    public var first: Int
    public var last: Int

    public init(first: Int, last: Int) {
        self.first = first
        self.last = last
    }
}

public struct AppDto: Codable, Equatable, Sendable {
    public var applicationId: String
    public var flavor: String
    public var versionCode: Int
    public var versionName: String

    public init(applicationId: String, flavor: String, versionCode: Int, versionName: String) {
        self.applicationId = applicationId
        self.flavor = flavor
        self.versionCode = versionCode
        self.versionName = versionName
    }
}

public struct ManifestDto: Codable, Equatable, Sendable {
    public var backupFormatVersion: Int
    public var createdAtEpochMillis: Int64
    public var app: AppDto
    public var databaseSchemaVersion: Int

    public init(
        backupFormatVersion: Int,
        createdAtEpochMillis: Int64,
        app: AppDto,
        databaseSchemaVersion: Int
    ) {
        self.backupFormatVersion = backupFormatVersion
        self.createdAtEpochMillis = createdAtEpochMillis
        self.app = app
        self.databaseSchemaVersion = databaseSchemaVersion
    }
}

public struct AlarmDto: Codable, Equatable, Sendable {
    public var alarmId: Int64
    public var alarmHourOfDay: Int
    public var alarmMinute: Int
    public var nextAlarmTimeInMillis: Int64
    public var repeatingAlarmDays: [String]?
    public var numberOfSnoozes: Int
    public var snoozeDurationInMinutes: Int
    public var ringtone: String
    public var hasCustomRingtoneFile: Bool
    public var alarmVolumePercentage: Int
    public var areVibrationsEnabled: Bool
    public var vibrationIntensityPercentage: Int?
    public var isUsingCode: Bool
    public var assignedCodeId: Int64?
    public var isOpenCodeLinkEnabled: Bool?
    public var cancelLockDurationInMinutes: Int?
    public var isEmergencyTaskEnabled: Bool?
    public var alarmLabel: String?
    public var gentleWakeUpDurationInSeconds: Int?
    public var temporaryMuteDurationInSeconds: Int?

    public init(
        alarmId: Int64,
        alarmHourOfDay: Int,
        alarmMinute: Int,
        nextAlarmTimeInMillis: Int64,
        repeatingAlarmDays: [String]?,
        numberOfSnoozes: Int,
        snoozeDurationInMinutes: Int,
        ringtone: String,
        hasCustomRingtoneFile: Bool,
        alarmVolumePercentage: Int,
        areVibrationsEnabled: Bool,
        vibrationIntensityPercentage: Int?,
        isUsingCode: Bool,
        assignedCodeId: Int64?,
        isOpenCodeLinkEnabled: Bool?,
        cancelLockDurationInMinutes: Int?,
        isEmergencyTaskEnabled: Bool?,
        alarmLabel: String?,
        gentleWakeUpDurationInSeconds: Int?,
        temporaryMuteDurationInSeconds: Int?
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
        self.areVibrationsEnabled = areVibrationsEnabled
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

public struct AlarmsDto: Codable, Equatable, Sendable {
    public var alarms: [AlarmDto]

    public init(alarms: [AlarmDto] = []) {
        self.alarms = alarms
    }
}

public struct CodeDto: Codable, Equatable, Sendable {
    public var codeId: Int64
    public var value: String
    public var name: String?

    public init(codeId: Int64, value: String, name: String?) {
        self.codeId = codeId
        self.value = value
        self.name = name
    }
}

public struct CodesDto: Codable, Equatable, Sendable {
    public var codes: [CodeDto]

    public init(codes: [CodeDto] = []) {
        self.codes = codes
    }
}

public struct PreferencesDto: Codable, Equatable, Sendable {
    public var defaultAlarmCodeId: Int64?
    public var emergencySliderRange: IntRangeDto?
    public var emergencyRequiredMatches: Int?
    public var emergencyDisableRepeatingAlarms: Bool?
    public var theme: Theme?

    public init(
        defaultAlarmCodeId: Int64? = nil,
        emergencySliderRange: IntRangeDto? = nil,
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

// MARK: - Backup Mappers (Mirrors BackupMappers.kt exactly)

public extension AlarmEntity {
    func toBackupAlarm() -> BackupAlarm {
        BackupAlarm(
            alarmId: alarmId,
            alarmHourOfDay: alarmHourOfDay,
            alarmMinute: alarmMinute,
            nextAlarmTimeInMillis: nextAlarmTimeInMillis,
            repeatingAlarmDays: repeatingAlarmDays,
            numberOfSnoozes: numberOfSnoozes,
            snoozeDurationInMinutes: snoozeDurationInMinutes,
            ringtone: ringtone,
            hasCustomRingtoneFile: customRingtoneUriString != nil,
            alarmVolumePercentage: alarmVolumePercentage,
            vibrationIntensityPercentage: vibrationIntensityPercentage,
            isUsingCode: isUsingCode,
            assignedCodeId: assignedCodeId,
            isOpenCodeLinkEnabled: isOpenCodeLinkEnabled,
            cancelLockDurationInMinutes: cancelLockDurationInMinutes,
            isEmergencyTaskEnabled: isEmergencyTaskEnabled,
            alarmLabel: alarmLabel,
            gentleWakeUpDurationInSeconds: gentleWakeUpDurationInSeconds,
            temporaryMuteDurationInSeconds: temporaryMuteDurationInSeconds
        )
    }
}

public extension CodeEntity {
    func toBackupCode() -> BackupCode {
        BackupCode(codeId: codeId, value: value, name: name)
    }
}

public extension BackupCode {
    func toCodeEntity() -> CodeEntity {
        CodeEntity(codeId: 0, value: value, name: name)
    }
}

public extension BackupAlarm {
    func toAlarmEntity(assignedCodeId: Int64?) -> AlarmEntity {
        AlarmEntity(
            alarmId: 0,
            alarmHourOfDay: alarmHourOfDay,
            alarmMinute: alarmMinute,
            isAlarmEnabled: false,
            isAlarmRunning: false,
            nextAlarmTimeInMillis: nextAlarmTimeInMillis,
            repeatingAlarmDays: repeatingAlarmDays,
            numberOfSnoozes: numberOfSnoozes,
            snoozeDurationInMinutes: snoozeDurationInMinutes,
            numberOfSnoozesLeft: numberOfSnoozes,
            isAlarmSnoozed: false,
            nextSnoozedAlarmTimeInMillis: nil,
            ringtone: ringtone,
            customRingtoneUriString: nil,
            alarmVolumePercentage: alarmVolumePercentage,
            vibrationIntensityPercentage: vibrationIntensityPercentage,
            isUsingCode: isUsingCode,
            assignedCodeId: assignedCodeId,
            isOpenCodeLinkEnabled: isOpenCodeLinkEnabled,
            cancelLockDurationInMinutes: cancelLockDurationInMinutes,
            isEmergencyTaskEnabled: isEmergencyTaskEnabled,
            alarmLabel: alarmLabel,
            gentleWakeUpDurationInSeconds: gentleWakeUpDurationInSeconds,
            temporaryMuteDurationInSeconds: temporaryMuteDurationInSeconds,
            skipAlarmUntilTimeInMillis: nil
        )
    }
}

public extension BackupMetadata {
    func toManifestDto() -> ManifestDto {
        ManifestDto(
            backupFormatVersion: backupFormatVersion,
            createdAtEpochMillis: createdAtEpochMillis,
            app: AppDto(
                applicationId: applicationId,
                flavor: flavor,
                versionCode: versionCode,
                versionName: versionName
            ),
            databaseSchemaVersion: databaseSchemaVersion
        )
    }
}

public extension ManifestDto {
    func toBackupMetadata() -> BackupMetadata {
        BackupMetadata(
            backupFormatVersion: backupFormatVersion,
            createdAtEpochMillis: createdAtEpochMillis,
            applicationId: app.applicationId,
            flavor: app.flavor,
            versionCode: app.versionCode,
            versionName: app.versionName,
            databaseSchemaVersion: databaseSchemaVersion
        )
    }
}

public extension BackupAlarm {
    func toAlarmDto() -> AlarmDto {
        let daysArray: [String]?
        if let repeatingAlarmDays {
            daysArray = repeatingAlarmDays
                .components(separatedBy: BackupMapperConstants.repeatingAlarmDaysSeparator)
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        } else {
            daysArray = nil
        }

        return AlarmDto(
            alarmId: alarmId,
            alarmHourOfDay: alarmHourOfDay,
            alarmMinute: alarmMinute,
            nextAlarmTimeInMillis: nextAlarmTimeInMillis,
            repeatingAlarmDays: daysArray,
            numberOfSnoozes: numberOfSnoozes,
            snoozeDurationInMinutes: snoozeDurationInMinutes,
            ringtone: ringtone,
            hasCustomRingtoneFile: hasCustomRingtoneFile,
            alarmVolumePercentage: alarmVolumePercentage,
            areVibrationsEnabled: areVibrationsEnabled(intensityPercentage: vibrationIntensityPercentage),
            vibrationIntensityPercentage: vibrationIntensityPercentage,
            isUsingCode: isUsingCode,
            assignedCodeId: assignedCodeId,
            isOpenCodeLinkEnabled: isOpenCodeLinkEnabled,
            cancelLockDurationInMinutes: cancelLockDurationInMinutes,
            isEmergencyTaskEnabled: isEmergencyTaskEnabled,
            alarmLabel: alarmLabel,
            gentleWakeUpDurationInSeconds: gentleWakeUpDurationInSeconds,
            temporaryMuteDurationInSeconds: temporaryMuteDurationInSeconds
        )
    }
}

public extension AlarmDto {
    func toBackupAlarm() -> BackupAlarm {
        let normalizedDays: String?
        if let repeatingAlarmDays {
            let validNames = repeatingAlarmDays.compactMap { dayName -> String? in
                let upper = dayName.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                let allNames = DayOfWeek.allCases.map(\.rawValueString)
                return allNames.contains(upper) ? upper : nil
            }
            if validNames.isEmpty {
                normalizedDays = nil
            } else {
                normalizedDays = validNames.joined(separator: BackupMapperConstants.repeatingAlarmDaysSeparator)
            }
        } else {
            normalizedDays = nil
        }

        let resolvedRingtone = Alarm.Ringtone(rawValue: ringtone) ?? .gentleGuitar

        let resolvedVibration: Int
        if let explicit = vibrationIntensityPercentage {
            resolvedVibration = max(
                AlarmConstants.disabledVibrationIntensityPercentage,
                min(AlarmConstants.maxVibrationIntensityPercentage, explicit)
            )
        } else {
            resolvedVibration = areVibrationsEnabled
                ? AlarmConstants.defaultVibrationIntensityPercentage
                : AlarmConstants.disabledVibrationIntensityPercentage
        }

        return BackupAlarm(
            alarmId: alarmId,
            alarmHourOfDay: alarmHourOfDay,
            alarmMinute: alarmMinute,
            nextAlarmTimeInMillis: nextAlarmTimeInMillis,
            repeatingAlarmDays: normalizedDays,
            numberOfSnoozes: numberOfSnoozes,
            snoozeDurationInMinutes: snoozeDurationInMinutes,
            ringtone: resolvedRingtone.rawValue,
            hasCustomRingtoneFile: hasCustomRingtoneFile,
            alarmVolumePercentage: alarmVolumePercentage,
            vibrationIntensityPercentage: resolvedVibration,
            isUsingCode: isUsingCode,
            assignedCodeId: assignedCodeId,
            isOpenCodeLinkEnabled: isOpenCodeLinkEnabled ?? false,
            cancelLockDurationInMinutes: cancelLockDurationInMinutes ?? AlarmConstants.defaultCancelLockDurationInMinutes,
            isEmergencyTaskEnabled: isEmergencyTaskEnabled ?? true,
            alarmLabel: alarmLabel,
            gentleWakeUpDurationInSeconds: gentleWakeUpDurationInSeconds ?? AlarmConstants.defaultGentleWakeUpDurationInSeconds,
            temporaryMuteDurationInSeconds: temporaryMuteDurationInSeconds ?? AlarmConstants.defaultTemporaryMuteDurationInSeconds
        )
    }
}

public extension BackupCode {
    func toCodeDto() -> CodeDto {
        CodeDto(codeId: codeId, value: value, name: name)
    }
}

public extension CodeDto {
    func toBackupCode() -> BackupCode {
        BackupCode(codeId: codeId, value: value, name: name)
    }
}

public extension BackupPreferences {
    func toPreferencesDto() -> PreferencesDto {
        PreferencesDto(
            defaultAlarmCodeId: defaultAlarmCodeId,
            emergencySliderRange: emergencySliderRange.map {
                IntRangeDto(first: $0.lowerBound, last: $0.upperBound)
            },
            emergencyRequiredMatches: emergencyRequiredMatches,
            emergencyDisableRepeatingAlarms: emergencyDisableRepeatingAlarms,
            theme: theme
        )
    }
}

public extension PreferencesDto {
    func toBackupPreferences() -> BackupPreferences {
        let range: ClosedRange<Int>?
        if let dto = emergencySliderRange, dto.first <= dto.last {
            range = dto.first...dto.last
        } else {
            range = nil
        }

        return BackupPreferences(
            defaultAlarmCodeId: defaultAlarmCodeId,
            emergencySliderRange: range,
            emergencyRequiredMatches: emergencyRequiredMatches,
            emergencyDisableRepeatingAlarms: emergencyDisableRepeatingAlarms,
            theme: theme ?? .default
        )
    }
}

public enum BackupMapperConstants {
    public static let repeatingAlarmDaysSeparator = ", "
}

// MARK: - Zip Backup Codec

public final class ZipBackupCodec: BackupCodec {
    private let appInfo: AppInfo
    private let clock: Clock
    private let fileManager: FileManager

    public init(
        appInfo: AppInfo = AppInfo(),
        clock: Clock = SystemClock(),
        fileManager: FileManager = .default
    ) {
        self.appInfo = appInfo
        self.clock = clock
        self.fileManager = fileManager
    }

    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private var decoder: JSONDecoder {
        JSONDecoder()
    }

    public func write(
        bundle: BackupBundle,
        destinationUriString: String,
        openRingtone: (Int64) -> Data?
    ) throws {
        let manifestDto = currentBackupMetadata().toManifestDto()
        let alarmsDto = AlarmsDto(alarms: bundle.alarms.map { $0.toAlarmDto() })
        let codesDto = CodesDto(codes: bundle.codes.map { $0.toCodeDto() })
        let preferencesDto = bundle.preferences.toPreferencesDto()

        let stagingDir = fileManager.temporaryDirectory
            .appendingPathComponent("qralarm_zip_stage_\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: stagingDir) }

        try encoder.encode(manifestDto).write(to: stagingDir.appendingPathComponent("manifest.json"))
        try encoder.encode(alarmsDto).write(to: stagingDir.appendingPathComponent("alarms.json"))
        try encoder.encode(codesDto).write(to: stagingDir.appendingPathComponent("codes.json"))
        try encoder.encode(preferencesDto).write(to: stagingDir.appendingPathComponent("preferences.json"))

        let ringtonesDir = stagingDir.appendingPathComponent("ringtones", isDirectory: true)
        try fileManager.createDirectory(at: ringtonesDir, withIntermediateDirectories: true)
        for backupAlarm in bundle.alarms where backupAlarm.hasCustomRingtoneFile {
            if let data = openRingtone(backupAlarm.alarmId) {
                try data.write(to: ringtonesDir.appendingPathComponent("\(backupAlarm.alarmId)"))
            }
        }

        let outputURL = resolveLocalURL(destinationUriString)
        if fileManager.fileExists(atPath: outputURL.path) {
            try fileManager.removeItem(at: outputURL)
        }
        try packDirectory(stagingDir, toZipAt: outputURL)
    }

    public func open(sourceUriString: String) throws -> BackupReader {
        let sourceURL = resolveLocalURL(sourceUriString)
        guard fileManager.fileExists(atPath: sourceURL.path) else {
            throw BackupFormatException.notAQRAlarmBackup
        }

        let extractDir = fileManager.temporaryDirectory
            .appendingPathComponent("qralarm_zip_read_\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: extractDir, withIntermediateDirectories: true)

        do {
            try unpackZip(sourceURL, toDirectory: extractDir)
        } catch {
            try? fileManager.removeItem(at: extractDir)
            throw BackupFormatException.notAQRAlarmBackup
        }

        let manifestURL = extractDir.appendingPathComponent("manifest.json")
        guard fileManager.fileExists(atPath: manifestURL.path) else {
            try? fileManager.removeItem(at: extractDir)
            throw BackupFormatException.notAQRAlarmBackup
        }

        let manifest: ManifestDto
        do {
            let data = try Data(contentsOf: manifestURL)
            manifest = try decoder.decode(ManifestDto.self, from: data)
        } catch {
            try? fileManager.removeItem(at: extractDir)
            throw BackupFormatException.notAQRAlarmBackup
        }

        if manifest.backupFormatVersion > BackupConstants.currentBackupFormatVersion {
            try? fileManager.removeItem(at: extractDir)
            throw BackupFormatException.unsupportedFormatVersion(fileFormatVersion: manifest.backupFormatVersion)
        }

        let alarmsDto = readJsonEntry(AlarmsDto.self, from: extractDir.appendingPathComponent("alarms.json")) ?? AlarmsDto()
        let codesDto = readJsonEntry(CodesDto.self, from: extractDir.appendingPathComponent("codes.json")) ?? CodesDto()
        let preferencesDto = readJsonEntry(PreferencesDto.self, from: extractDir.appendingPathComponent("preferences.json")) ?? PreferencesDto()

        let bundle = BackupBundle(
            alarms: alarmsDto.alarms.map { $0.toBackupAlarm() },
            codes: codesDto.codes
                .filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .map { $0.toBackupCode() },
            preferences: preferencesDto.toBackupPreferences()
        )

        return LocalBackupReader(
            metadata: manifest.toBackupMetadata(),
            bundle: bundle,
            extractDirectory: extractDir,
            fileManager: fileManager
        )
    }

    private func readJsonEntry<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private func currentBackupMetadata() -> BackupMetadata {
        BackupMetadata(
            backupFormatVersion: BackupConstants.currentBackupFormatVersion,
            createdAtEpochMillis: clock.millis(),
            applicationId: appInfo.applicationId,
            flavor: BackupConstants.backupFlavor,
            versionCode: appInfo.versionCode,
            versionName: appInfo.versionName,
            databaseSchemaVersion: AlarmConstants.databaseSchemaVersion
        )
    }

    private func resolveLocalURL(_ uriString: String) -> URL {
        if uriString.hasPrefix("file://"), let url = URL(string: uriString) {
            return url
        }
        if uriString.hasPrefix("/") {
            return URL(fileURLWithPath: uriString)
        }
        return URL(fileURLWithPath: uriString)
    }

    private func packDirectory(_ directory: URL, toZipAt zipURL: URL) throws {
        let fileManager = self.fileManager
        guard let enumerator = fileManager.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey]) else {
            throw CocoaError(.fileReadUnknown)
        }

        var entries: [(name: String, data: Data)] = []
        let basePath = directory.standardizedFileURL.path
        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey])
            guard values.isRegularFile == true else { continue }
            let fullPath = fileURL.standardizedFileURL.path
            var relative = String(fullPath.dropFirst(basePath.count))
            if relative.hasPrefix("/") { relative.removeFirst() }
            let data = try Data(contentsOf: fileURL)
            entries.append((relative, data))
        }

        let zipData = PureSwiftZipBuilder.buildStoredZip(entries: entries)
        try zipData.write(to: zipURL, options: .atomic)
    }

    private func unpackZip(_ zipURL: URL, toDirectory directory: URL) throws {
        let data = try Data(contentsOf: zipURL)
        let files = try PureSwiftZipReader.extractAllEntries(from: data)
        let fileManager = self.fileManager
        for (entryName, entryData) in files {
            let safePath = entryName
                .replacingOccurrences(of: "..", with: "_")
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !safePath.isEmpty else { continue }
            let target = directory.appendingPathComponent(safePath)
            try fileManager.createDirectory(
                at: target.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try entryData.write(to: target, options: .atomic)
        }
    }
}

// MARK: - Pure Swift ZIP Builder & Reader (iOS-safe, zero external processes)

public enum PureSwiftZipError: Error, Equatable {
    case invalidArchive
    case unsupportedCompressionMethod(UInt16)
    case decompressionFailed
}

public enum PureSwiftZipBuilder {
    public static func buildStoredZip(entries: [(name: String, data: Data)]) -> Data {
        var archive = Data()
        var centralDirectory = Data()

        for entry in entries {
            let nameBytes = Array(entry.name.utf8)
            let crc = crc32(entry.data)
            let size = UInt32(entry.data.count)
            let localHeaderOffset = UInt32(archive.count)

            // Local file header
            appendUInt32LE(0x04034b50, to: &archive)
            appendUInt16LE(20, to: &archive) // version needed
            appendUInt16LE(0x0800, to: &archive) // UTF-8 flag
            appendUInt16LE(0, to: &archive) // method 0 = stored
            appendUInt16LE(0, to: &archive) // mod time
            appendUInt16LE(0, to: &archive) // mod date
            appendUInt32LE(crc, to: &archive)
            appendUInt32LE(size, to: &archive)
            appendUInt32LE(size, to: &archive)
            appendUInt16LE(UInt16(nameBytes.count), to: &archive)
            appendUInt16LE(0, to: &archive) // extra length
            archive.append(contentsOf: nameBytes)
            archive.append(entry.data)

            // Central directory header
            appendUInt32LE(0x02014b50, to: &centralDirectory)
            appendUInt16LE(20, to: &centralDirectory) // version made by
            appendUInt16LE(20, to: &centralDirectory) // version needed
            appendUInt16LE(0x0800, to: &centralDirectory) // UTF-8 flag
            appendUInt16LE(0, to: &centralDirectory) // method 0
            appendUInt16LE(0, to: &centralDirectory) // mod time
            appendUInt16LE(0, to: &centralDirectory) // mod date
            appendUInt32LE(crc, to: &centralDirectory)
            appendUInt32LE(size, to: &centralDirectory)
            appendUInt32LE(size, to: &centralDirectory)
            appendUInt16LE(UInt16(nameBytes.count), to: &centralDirectory)
            appendUInt16LE(0, to: &centralDirectory) // extra length
            appendUInt16LE(0, to: &centralDirectory) // comment length
            appendUInt16LE(0, to: &centralDirectory) // disk number start
            appendUInt16LE(0, to: &centralDirectory) // internal attrs
            appendUInt32LE(0, to: &centralDirectory) // external attrs
            appendUInt32LE(localHeaderOffset, to: &centralDirectory)
            centralDirectory.append(contentsOf: nameBytes)
        }

        let centralDirectoryOffset = UInt32(archive.count)
        let centralDirectorySize = UInt32(centralDirectory.count)
        archive.append(centralDirectory)

        // End of central directory record
        appendUInt32LE(0x06054b50, to: &archive)
        appendUInt16LE(0, to: &archive) // disk number
        appendUInt16LE(0, to: &archive) // disk with central dir
        appendUInt16LE(UInt16(entries.count), to: &archive)
        appendUInt16LE(UInt16(entries.count), to: &archive)
        appendUInt32LE(centralDirectorySize, to: &archive)
        appendUInt32LE(centralDirectoryOffset, to: &archive)
        appendUInt16LE(0, to: &archive) // comment length

        return archive
    }

    public static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                let mask = UInt32(bitPattern: -Int32(crc & 1))
                crc = (crc >> 1) ^ (0xEDB88320 & mask)
            }
        }
        return ~crc
    }

    private static func appendUInt16LE(_ value: UInt16, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private static func appendUInt32LE(_ value: UInt32, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
}

public enum PureSwiftZipReader {
    public static func extractAllEntries(from archive: Data) throws -> [(name: String, data: Data)] {
        let bytes = [UInt8](archive)
        guard bytes.count >= 22 else { throw PureSwiftZipError.invalidArchive }

        // Locate End of Central Directory signature (0x06054b50) scanning backwards.
        var eocdIndex: Int?
        let minEocdOffset = max(0, bytes.count - 65557)
        var i = bytes.count - 22
        while i >= minEocdOffset {
            if readUInt32LE(bytes, at: i) == 0x06054b50 {
                eocdIndex = i
                break
            }
            i -= 1
        }
        guard let eocd = eocdIndex else { throw PureSwiftZipError.invalidArchive }

        let totalEntries = Int(readUInt16LE(bytes, at: eocd + 10))
        let centralDirOffset = Int(readUInt32LE(bytes, at: eocd + 16))

        var cursor = centralDirOffset
        var results: [(name: String, data: Data)] = []

        for _ in 0..<totalEntries {
            guard cursor + 46 <= bytes.count else { throw PureSwiftZipError.invalidArchive }
            let sig = readUInt32LE(bytes, at: cursor)
            guard sig == 0x02014b50 else { throw PureSwiftZipError.invalidArchive }

            let method = readUInt16LE(bytes, at: cursor + 10)
            let compressedSize = Int(readUInt32LE(bytes, at: cursor + 20))
            let nameLength = Int(readUInt16LE(bytes, at: cursor + 28))
            let extraLength = Int(readUInt16LE(bytes, at: cursor + 30))
            let commentLength = Int(readUInt16LE(bytes, at: cursor + 32))
            let localHeaderOffset = Int(readUInt32LE(bytes, at: cursor + 42))

            let nameStart = cursor + 46
            guard nameStart + nameLength <= bytes.count else { throw PureSwiftZipError.invalidArchive }
            let nameBytes = Data(bytes[nameStart..<(nameStart + nameLength)])
            let name = String(data: nameBytes, encoding: .utf8) ?? ""

            cursor = nameStart + nameLength + extraLength + commentLength

            // Skip directories
            if name.hasSuffix("/") { continue }

            // Read local header to find data offset
            guard localHeaderOffset + 30 <= bytes.count,
                  readUInt32LE(bytes, at: localHeaderOffset) == 0x04034b50 else {
                throw PureSwiftZipError.invalidArchive
            }
            let localNameLen = Int(readUInt16LE(bytes, at: localHeaderOffset + 26))
            let localExtraLen = Int(readUInt16LE(bytes, at: localHeaderOffset + 28))
            let dataStart = localHeaderOffset + 30 + localNameLen + localExtraLen
            guard dataStart + compressedSize <= bytes.count else { throw PureSwiftZipError.invalidArchive }

            let payload = Data(bytes[dataStart..<(dataStart + compressedSize)])

            switch method {
            case 0:
                results.append((name, payload))
            case 8:
                if let inflated = inflateRawDeflate(payload) {
                    results.append((name, inflated))
                } else {
                    throw PureSwiftZipError.decompressionFailed
                }
            default:
                throw PureSwiftZipError.unsupportedCompressionMethod(method)
            }
        }

        return results
    }

    private static func readUInt16LE(_ bytes: [UInt8], at offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readUInt32LE(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    private static func inflateRawDeflate(_ compressed: Data) -> Data? {
        // Attempt zlib-compatible decompression via raw DEFLATE stream (RFC 1951).
        // If the caller provided a zlib header (CMF/FLG), strip the 2-byte header; try both layouts.
        let stripped: Data
        if compressed.count >= 6 {
            let cmf = compressed[compressed.startIndex]
            let flg = compressed[compressed.startIndex + 1]
            let isValidZlibHeader = (Int(cmf) * 256 + Int(flg)) % 31 == 0 && (cmf & 0x0F) == 8
            if isValidZlibHeader {
                stripped = compressed.subdata(in: (compressed.startIndex + 2)..<(compressed.endIndex - 4))
            } else {
                stripped = compressed
            }
        } else {
            stripped = compressed
        }
        return ZlibRawDecompress.decompressRawDeflate(stripped)
    }
}

private enum ZlibRawDecompress {
    private static let compressionZlibRaw = compression_algorithm(rawValue: 0x205)

    static func decompressRawDeflate(_ input: Data) -> Data? {
        guard !input.isEmpty else { return Data() }
        let capacity = max(input.count * 8, 65536)
        var output = [UInt8](repeating: 0, count: capacity)
        let decodedSize: Int = input.withUnsafeBytes { srcPtr in
            output.withUnsafeMutableBytes { dstPtr in
                guard let src = srcPtr.bindMemory(to: UInt8.self).baseAddress,
                      let dst = dstPtr.bindMemory(to: UInt8.self).baseAddress else {
                    return 0
                }
                return compression_decode_buffer(dst, capacity, src, input.count, nil, compressionZlibRaw)
            }
        }
        guard decodedSize > 0 else { return nil }
        return Data(output.prefix(decodedSize))
    }
}

private final class LocalBackupReader: BackupReader {
    let metadata: BackupMetadata
    let bundle: BackupBundle
    private let extractDirectory: URL
    private let fileManager: FileManager

    init(
        metadata: BackupMetadata,
        bundle: BackupBundle,
        extractDirectory: URL,
        fileManager: FileManager
    ) {
        self.metadata = metadata
        self.bundle = bundle
        self.extractDirectory = extractDirectory
        self.fileManager = fileManager
    }

    func openRingtone(oldAlarmId: Int64) -> Data? {
        let url = extractDirectory
            .appendingPathComponent("ringtones", isDirectory: true)
            .appendingPathComponent("\(oldAlarmId)")
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return try? Data(contentsOf: url)
    }

    func close() {
        try? fileManager.removeItem(at: extractDirectory)
    }
}

// MARK: - CreateBackup & RestoreBackup

public final class CreateBackup {
    private let backupRepository: BackupRepository
    private let codesRepository: CodesRepository
    private let userDataRepository: UserDataRepository
    private let alarmRingtoneStorage: AlarmRingtoneStorage
    private let backupCodec: BackupCodec

    public init(
        backupRepository: BackupRepository,
        codesRepository: CodesRepository,
        userDataRepository: UserDataRepository,
        alarmRingtoneStorage: AlarmRingtoneStorage,
        backupCodec: BackupCodec
    ) {
        self.backupRepository = backupRepository
        self.codesRepository = codesRepository
        self.userDataRepository = userDataRepository
        self.alarmRingtoneStorage = alarmRingtoneStorage
        self.backupCodec = backupCodec
    }

    public func invoke(destinationUriString: String) -> AppResult<Bool, BackupError> {
        let bundle = BackupBundle(
            alarms: backupRepository.readAlarmsForBackup(),
            codes: backupRepository.readCodesForBackup(),
            preferences: BackupPreferences(
                defaultAlarmCodeId: codesRepository.getDefaultAlarmCode()?.codeId,
                emergencySliderRange: userDataRepository.emergencySliderRange,
                emergencyRequiredMatches: userDataRepository.emergencyRequiredMatches,
                emergencyDisableRepeatingAlarms: userDataRepository.isEmergencyDisableRepeatingAlarmsEnabled,
                theme: userDataRepository.theme
            )
        )

        do {
            try backupCodec.write(
                bundle: bundle,
                destinationUriString: destinationUriString,
                openRingtone: { [alarmRingtoneStorage] alarmId in
                    alarmRingtoneStorage.openForAlarm(alarmId: alarmId)
                }
            )
            return .success(true)
        } catch {
            return .error(.ioFailure)
        }
    }
}

public final class RestoreBackup {
    private let backupRepository: BackupRepository
    private let alarmsRepository: AlarmsRepository
    private let codesRepository: CodesRepository
    private let userDataRepository: UserDataRepository
    private let alarmRingtoneStorage: AlarmRingtoneStorage
    private let alarmScheduler: AlarmScheduler
    private let backupCodec: BackupCodec

    public init(
        backupRepository: BackupRepository,
        alarmsRepository: AlarmsRepository,
        codesRepository: CodesRepository,
        userDataRepository: UserDataRepository,
        alarmRingtoneStorage: AlarmRingtoneStorage,
        alarmScheduler: AlarmScheduler,
        backupCodec: BackupCodec
    ) {
        self.backupRepository = backupRepository
        self.alarmsRepository = alarmsRepository
        self.codesRepository = codesRepository
        self.userDataRepository = userDataRepository
        self.alarmRingtoneStorage = alarmRingtoneStorage
        self.alarmScheduler = alarmScheduler
        self.backupCodec = backupCodec
    }

    public func invoke(sourceUriString: String) -> AppResult<Bool, BackupError> {
        let reader: BackupReader
        do {
            reader = try backupCodec.open(sourceUriString: sourceUriString)
        } catch BackupFormatException.notAQRAlarmBackup {
            return .error(.notAQRAlarmBackup)
        } catch BackupFormatException.unsupportedFormatVersion(let fileVersion) {
            return .error(.unsupportedFormatVersion(
                fileFormatVersion: fileVersion,
                supportedFormatVersion: BackupConstants.currentBackupFormatVersion
            ))
        } catch {
            return .error(.ioFailure)
        }

        defer { reader.close() }

        let replacedAlarmIds = backupRepository.getAllAlarmIds()
        let mappings: RestoreIdMappings
        do {
            mappings = try backupRepository.replaceAll(
                codes: reader.bundle.codes,
                alarms: reader.bundle.alarms
            )
        } catch {
            return .error(.ioFailure)
        }

        for alarmId in replacedAlarmIds {
            alarmScheduler.cancelAlarm(alarmId: alarmId)
            alarmScheduler.cancelUpcomingAlarmNotification(alarmId: alarmId)
        }

        restoreRingtones(
            alarms: reader.bundle.alarms,
            reader: reader,
            alarmIdMap: mappings.alarmIdMap
        )

        restorePreferences(
            preferences: reader.bundle.preferences,
            codeIdMap: mappings.codeIdMap
        )

        for alarmId in replacedAlarmIds {
            alarmRingtoneStorage.deleteForAlarm(alarmId: alarmId)
        }

        return .success(true)
    }

    private func restoreRingtones(
        alarms: [BackupAlarm],
        reader: BackupReader,
        alarmIdMap: [Int64: Int64]
    ) {
        for backupAlarm in alarms where backupAlarm.hasCustomRingtoneFile {
            guard let restoredAlarmId = alarmIdMap[backupAlarm.alarmId] else { continue }
            if let data = reader.openRingtone(oldAlarmId: backupAlarm.alarmId),
               let restoredUri = alarmRingtoneStorage.writeForAlarm(alarmId: restoredAlarmId, data: data) {
                try? alarmsRepository.setAlarmRingtoneUri(alarmId: restoredAlarmId, uri: restoredUri)
            } else {
                try? alarmsRepository.setAlarmRingtoneUri(alarmId: restoredAlarmId, uri: nil)
                try? alarmsRepository.setAlarmRingtone(alarmId: restoredAlarmId, ringtone: .gentleGuitar)
            }
        }
    }

    private func restorePreferences(
        preferences: BackupPreferences,
        codeIdMap: [Int64: Int64]
    ) {
        if let sliderRange = preferences.emergencySliderRange {
            userDataRepository.setEmergencySliderRange(range: sliderRange)
        }
        if let requiredMatches = preferences.emergencyRequiredMatches {
            userDataRepository.setEmergencyRequiredMatches(matches: requiredMatches)
        }
        if let disableRepeating = preferences.emergencyDisableRepeatingAlarms {
            userDataRepository.setEmergencyDisableRepeatingAlarms(disable: disableRepeating)
        }
        if let theme = preferences.theme {
            userDataRepository.setTheme(theme: theme)
        }
        let mappedDefaultId = preferences.defaultAlarmCodeId.flatMap { codeIdMap[$0] }
        try? codesRepository.setDefaultAlarmCodeById(codeId: mappedDefaultId)
    }
}
