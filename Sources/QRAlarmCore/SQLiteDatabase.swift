// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Combine
import SQLite3

// MARK: - SQLite Error

public enum SQLiteStoreError: Error, LocalizedError, Equatable {
    case openFailed(String)
    case prepareFailed(String)
    case stepFailed(String)
    case executionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "SQLite open failed: \(msg)"
        case .prepareFailed(let msg): return "SQLite prepare failed: \(msg)"
        case .stepFailed(let msg): return "SQLite step failed: \(msg)"
        case .executionFailed(let msg): return "SQLite execution failed: \(msg)"
        }
    }
}

// MARK: - SQLite Database Core

public final class QRAlarmDatabase: @unchecked Sendable {
    private let lock = NSRecursiveLock()
    private var db: OpaquePointer?
    public let path: String

    public init(path: String) throws {
        self.path = path
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(path, &handle, flags, nil) != SQLITE_OK {
            let msg = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            sqlite3_close(handle)
            throw SQLiteStoreError.openFailed(msg)
        }
        self.db = handle
        try initializeSchema()
    }

    public convenience init(inMemory: Bool = true) throws {
        if inMemory {
            try self.init(path: ":memory:")
        } else {
            let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let fileURL = dir.appendingPathComponent("qralarm.sqlite")
            try self.init(path: fileURL.path)
        }
    }

    deinit {
        lock.lock()
        if let db {
            sqlite3_close(db)
        }
        db = nil
        lock.unlock()
    }

    private func initializeSchema() throws {
        let sql = """
        PRAGMA foreign_keys = ON;
        CREATE TABLE IF NOT EXISTS code (
            codeId INTEGER PRIMARY KEY AUTOINCREMENT,
            value TEXT NOT NULL UNIQUE,
            name TEXT
        );
        CREATE TABLE IF NOT EXISTS alarm (
            alarmId INTEGER PRIMARY KEY AUTOINCREMENT,
            alarmHourOfDay INTEGER NOT NULL,
            alarmMinute INTEGER NOT NULL,
            isAlarmEnabled INTEGER NOT NULL,
            isAlarmRunning INTEGER NOT NULL,
            nextAlarmTimeInMillis INTEGER NOT NULL,
            repeatingAlarmDays TEXT,
            numberOfSnoozes INTEGER NOT NULL,
            snoozeDurationInMinutes INTEGER NOT NULL,
            numberOfSnoozesLeft INTEGER NOT NULL,
            isAlarmSnoozed INTEGER NOT NULL,
            nextSnoozedAlarmTimeInMillis INTEGER,
            ringtone TEXT NOT NULL,
            customRingtoneUriString TEXT,
            alarmVolumePercentage INTEGER NOT NULL DEFAULT 0,
            vibrationIntensityPercentage INTEGER NOT NULL,
            isUsingCode INTEGER NOT NULL,
            assignedCodeId INTEGER,
            isOpenCodeLinkEnabled INTEGER NOT NULL DEFAULT 0,
            cancelLockDurationInMinutes INTEGER NOT NULL DEFAULT 60,
            isEmergencyTaskEnabled INTEGER NOT NULL DEFAULT 1,
            alarmLabel TEXT,
            gentleWakeUpDurationInSeconds INTEGER NOT NULL,
            temporaryMuteDurationInSeconds INTEGER NOT NULL,
            skipAlarmUntilTimeInMillis INTEGER,
            FOREIGN KEY(assignedCodeId) REFERENCES code(codeId) ON DELETE SET NULL
        );
        CREATE INDEX IF NOT EXISTS idx_alarm_assignedCodeId ON alarm(assignedCodeId);
        CREATE TABLE IF NOT EXISTS preferences (
            key TEXT PRIMARY KEY,
            value TEXT
        );
        """
        try execute(sql)
    }

    public func execute(_ sql: String) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let db else { throw SQLiteStoreError.executionFailed("Database closed") }
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(errMsg)
            throw SQLiteStoreError.executionFailed(msg)
        }
    }

    public func run(_ sql: String, bind: (SQLiteStatement) throws -> Void = { _ in }) throws {
        lock.lock()
        defer { lock.unlock() }
        let stmt = try prepare(sql)
        defer { stmt.finalize() }
        try bind(stmt)
        let rc = sqlite3_step(stmt.raw)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else {
            throw SQLiteStoreError.stepFailed(lastErrorMessage())
        }
    }

    public func query<T>(_ sql: String, bind: (SQLiteStatement) throws -> Void = { _ in }, map: (SQLiteStatement) throws -> T) throws -> [T] {
        lock.lock()
        defer { lock.unlock() }
        let stmt = try prepare(sql)
        defer { stmt.finalize() }
        try bind(stmt)
        var results: [T] = []
        while sqlite3_step(stmt.raw) == SQLITE_ROW {
            results.append(try map(stmt))
        }
        return results
    }

    public func lastInsertRowId() -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        guard let db else { return 0 }
        return sqlite3_last_insert_rowid(db)
    }

    private func prepare(_ sql: String) throws -> SQLiteStatement {
        guard let db else { throw SQLiteStoreError.prepareFailed("Database closed") }
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) != SQLITE_OK {
            throw SQLiteStoreError.prepareFailed(lastErrorMessage())
        }
        guard let stmt else {
            throw SQLiteStoreError.prepareFailed("Null statement")
        }
        return SQLiteStatement(stmt)
    }

    private func lastErrorMessage() -> String {
        guard let db else { return "unknown" }
        return String(cString: sqlite3_errmsg(db))
    }
}

public final class SQLiteStatement {
    let raw: OpaquePointer

    init(_ raw: OpaquePointer) {
        self.raw = raw
    }

    func finalize() {
        sqlite3_finalize(raw)
    }

    public func bindInt(_ index: Int32, _ value: Int) {
        sqlite3_bind_int(raw, index, Int32(value))
    }

    public func bindInt64(_ index: Int32, _ value: Int64) {
        sqlite3_bind_int64(raw, index, sqlite3_int64(value))
    }

    public func bindInt64Nullable(_ index: Int32, _ value: Int64?) {
        if let value {
            sqlite3_bind_int64(raw, index, sqlite3_int64(value))
        } else {
            sqlite3_bind_null(raw, index)
        }
    }

    public func bindBool(_ index: Int32, _ value: Bool) {
        sqlite3_bind_int(raw, index, value ? 1 : 0)
    }

    public func bindText(_ index: Int32, _ value: String) {
        sqlite3_bind_text(raw, index, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
    }

    public func bindTextNullable(_ index: Int32, _ value: String?) {
        if let value {
            bindText(index, value)
        } else {
            sqlite3_bind_null(raw, index)
        }
    }

    public func columnInt(_ index: Int32) -> Int {
        Int(sqlite3_column_int(raw, index))
    }

    public func columnInt64(_ index: Int32) -> Int64 {
        Int64(sqlite3_column_int64(raw, index))
    }

    public func columnInt64Nullable(_ index: Int32) -> Int64? {
        if sqlite3_column_type(raw, index) == SQLITE_NULL { return nil }
        return Int64(sqlite3_column_int64(raw, index))
    }

    public func columnBool(_ index: Int32) -> Bool {
        sqlite3_column_int(raw, index) != 0
    }

    public func columnText(_ index: Int32) -> String {
        guard let ptr = sqlite3_column_text(raw, index) else { return "" }
        return String(cString: ptr)
    }

    public func columnTextNullable(_ index: Int32) -> String? {
        guard sqlite3_column_type(raw, index) != SQLITE_NULL,
              let ptr = sqlite3_column_text(raw, index) else {
            return nil
        }
        return String(cString: ptr)
    }
}

// MARK: - SQLite Alarms DAO & Repository

public final class SQLiteAlarmsDao {
    private let database: QRAlarmDatabase

    public init(database: QRAlarmDatabase) {
        self.database = database
    }

    public func upsertAlarm(_ entity: AlarmEntity) throws -> Int64 {
        if entity.alarmId == 0 {
            let sql = """
            INSERT INTO alarm (
                alarmHourOfDay, alarmMinute, isAlarmEnabled, isAlarmRunning,
                nextAlarmTimeInMillis, repeatingAlarmDays, numberOfSnoozes,
                snoozeDurationInMinutes, numberOfSnoozesLeft, isAlarmSnoozed,
                nextSnoozedAlarmTimeInMillis, ringtone, customRingtoneUriString,
                alarmVolumePercentage, vibrationIntensityPercentage, isUsingCode,
                assignedCodeId, isOpenCodeLinkEnabled, cancelLockDurationInMinutes,
                isEmergencyTaskEnabled, alarmLabel, gentleWakeUpDurationInSeconds,
                temporaryMuteDurationInSeconds, skipAlarmUntilTimeInMillis
            ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            """
            try database.run(sql) { s in
                bindEntityColumns(s, entity, startIndex: 1)
            }
            return database.lastInsertRowId()
        } else {
            let sql = """
            INSERT INTO alarm (
                alarmId, alarmHourOfDay, alarmMinute, isAlarmEnabled, isAlarmRunning,
                nextAlarmTimeInMillis, repeatingAlarmDays, numberOfSnoozes,
                snoozeDurationInMinutes, numberOfSnoozesLeft, isAlarmSnoozed,
                nextSnoozedAlarmTimeInMillis, ringtone, customRingtoneUriString,
                alarmVolumePercentage, vibrationIntensityPercentage, isUsingCode,
                assignedCodeId, isOpenCodeLinkEnabled, cancelLockDurationInMinutes,
                isEmergencyTaskEnabled, alarmLabel, gentleWakeUpDurationInSeconds,
                temporaryMuteDurationInSeconds, skipAlarmUntilTimeInMillis
            ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            ON CONFLICT(alarmId) DO UPDATE SET
                alarmHourOfDay = excluded.alarmHourOfDay,
                alarmMinute = excluded.alarmMinute,
                isAlarmEnabled = excluded.isAlarmEnabled,
                isAlarmRunning = excluded.isAlarmRunning,
                nextAlarmTimeInMillis = excluded.nextAlarmTimeInMillis,
                repeatingAlarmDays = excluded.repeatingAlarmDays,
                numberOfSnoozes = excluded.numberOfSnoozes,
                snoozeDurationInMinutes = excluded.snoozeDurationInMinutes,
                numberOfSnoozesLeft = excluded.numberOfSnoozesLeft,
                isAlarmSnoozed = excluded.isAlarmSnoozed,
                nextSnoozedAlarmTimeInMillis = excluded.nextSnoozedAlarmTimeInMillis,
                ringtone = excluded.ringtone,
                customRingtoneUriString = excluded.customRingtoneUriString,
                alarmVolumePercentage = excluded.alarmVolumePercentage,
                vibrationIntensityPercentage = excluded.vibrationIntensityPercentage,
                isUsingCode = excluded.isUsingCode,
                assignedCodeId = excluded.assignedCodeId,
                isOpenCodeLinkEnabled = excluded.isOpenCodeLinkEnabled,
                cancelLockDurationInMinutes = excluded.cancelLockDurationInMinutes,
                isEmergencyTaskEnabled = excluded.isEmergencyTaskEnabled,
                alarmLabel = excluded.alarmLabel,
                gentleWakeUpDurationInSeconds = excluded.gentleWakeUpDurationInSeconds,
                temporaryMuteDurationInSeconds = excluded.temporaryMuteDurationInSeconds,
                skipAlarmUntilTimeInMillis = excluded.skipAlarmUntilTimeInMillis
            """
            try database.run(sql) { s in
                s.bindInt64(1, entity.alarmId)
                bindEntityColumns(s, entity, startIndex: 2)
            }
            return entity.alarmId
        }
    }

    private func bindEntityColumns(_ s: SQLiteStatement, _ e: AlarmEntity, startIndex: Int32) {
        s.bindInt(startIndex + 0, e.alarmHourOfDay)
        s.bindInt(startIndex + 1, e.alarmMinute)
        s.bindBool(startIndex + 2, e.isAlarmEnabled)
        s.bindBool(startIndex + 3, e.isAlarmRunning)
        s.bindInt64(startIndex + 4, e.nextAlarmTimeInMillis)
        s.bindTextNullable(startIndex + 5, e.repeatingAlarmDays)
        s.bindInt(startIndex + 6, e.numberOfSnoozes)
        s.bindInt(startIndex + 7, e.snoozeDurationInMinutes)
        s.bindInt(startIndex + 8, e.numberOfSnoozesLeft)
        s.bindBool(startIndex + 9, e.isAlarmSnoozed)
        s.bindInt64Nullable(startIndex + 10, e.nextSnoozedAlarmTimeInMillis)
        s.bindText(startIndex + 11, e.ringtone)
        s.bindTextNullable(startIndex + 12, e.customRingtoneUriString)
        s.bindInt(startIndex + 13, e.alarmVolumePercentage)
        s.bindInt(startIndex + 14, e.vibrationIntensityPercentage)
        s.bindBool(startIndex + 15, e.isUsingCode)
        s.bindInt64Nullable(startIndex + 16, e.assignedCodeId)
        s.bindBool(startIndex + 17, e.isOpenCodeLinkEnabled)
        s.bindInt(startIndex + 18, e.cancelLockDurationInMinutes)
        s.bindBool(startIndex + 19, e.isEmergencyTaskEnabled)
        s.bindTextNullable(startIndex + 20, e.alarmLabel)
        s.bindInt(startIndex + 21, e.gentleWakeUpDurationInSeconds)
        s.bindInt(startIndex + 22, e.temporaryMuteDurationInSeconds)
        s.bindInt64Nullable(startIndex + 23, e.skipAlarmUntilTimeInMillis)
    }

    public func getAlarm(alarmId: Int64) -> AlarmEntity? {
        let sql = "SELECT * FROM alarm WHERE alarmId = ? LIMIT 1"
        return (try? database.query(sql, bind: { $0.bindInt64(1, alarmId) }, map: mapRow))?.first
    }

    public func getAllAlarms() -> [AlarmEntity] {
        let sql = "SELECT * FROM alarm ORDER BY alarmHourOfDay ASC, alarmMinute ASC, alarmId ASC"
        return (try? database.query(sql, map: mapRow)) ?? []
    }

    public func deleteAlarm(alarmId: Int64) throws {
        try database.run("DELETE FROM alarm WHERE alarmId = ?") { $0.bindInt64(1, alarmId) }
    }

    public func deleteAllAlarms() throws {
        try database.run("DELETE FROM alarm")
    }

    private func mapRow(_ s: SQLiteStatement) -> AlarmEntity {
        AlarmEntity(
            alarmId: s.columnInt64(0),
            alarmHourOfDay: s.columnInt(1),
            alarmMinute: s.columnInt(2),
            isAlarmEnabled: s.columnBool(3),
            isAlarmRunning: s.columnBool(4),
            nextAlarmTimeInMillis: s.columnInt64(5),
            repeatingAlarmDays: s.columnTextNullable(6),
            numberOfSnoozes: s.columnInt(7),
            snoozeDurationInMinutes: s.columnInt(8),
            numberOfSnoozesLeft: s.columnInt(9),
            isAlarmSnoozed: s.columnBool(10),
            nextSnoozedAlarmTimeInMillis: s.columnInt64Nullable(11),
            ringtone: s.columnText(12),
            customRingtoneUriString: s.columnTextNullable(13),
            alarmVolumePercentage: s.columnInt(14),
            vibrationIntensityPercentage: s.columnInt(15),
            isUsingCode: s.columnBool(16),
            assignedCodeId: s.columnInt64Nullable(17),
            isOpenCodeLinkEnabled: s.columnBool(18),
            cancelLockDurationInMinutes: s.columnInt(19),
            isEmergencyTaskEnabled: s.columnBool(20),
            alarmLabel: s.columnTextNullable(21),
            gentleWakeUpDurationInSeconds: s.columnInt(22),
            temporaryMuteDurationInSeconds: s.columnInt(23),
            skipAlarmUntilTimeInMillis: s.columnInt64Nullable(24)
        )
    }
}

// MARK: - SQLite Codes DAO

public final class SQLiteCodesDao {
    private let database: QRAlarmDatabase

    public init(database: QRAlarmDatabase) {
        self.database = database
    }

    public func insertCode(_ entity: CodeEntity) throws -> Int64 {
        let sql = "INSERT OR IGNORE INTO code (value, name) VALUES (?, ?)"
        try database.run(sql) { s in
            s.bindText(1, entity.value)
            s.bindTextNullable(2, entity.name)
        }
        let changes = (try? database.query("SELECT changes()", map: { $0.columnInt64(0) }))?.first ?? 0
        return changes > 0 ? database.lastInsertRowId() : -1
    }

    public func updateCode(_ entity: CodeEntity) throws {
        let sql = "UPDATE code SET value = ?, name = ? WHERE codeId = ?"
        try database.run(sql) { s in
            s.bindText(1, entity.value)
            s.bindTextNullable(2, entity.name)
            s.bindInt64(3, entity.codeId)
        }
    }

    public func getCode(codeId: Int64) -> CodeEntity? {
        let sql = "SELECT codeId, value, name FROM code WHERE codeId = ? LIMIT 1"
        return (try? database.query(sql, bind: { $0.bindInt64(1, codeId) }, map: mapRow))?.first
    }

    public func getCodeByValue(value: String) -> CodeEntity? {
        let sql = "SELECT codeId, value, name FROM code WHERE value = ? LIMIT 1"
        return (try? database.query(sql, bind: { $0.bindText(1, value) }, map: mapRow))?.first
    }

    public func getAllCodes() -> [CodeEntity] {
        let sql = "SELECT codeId, value, name FROM code ORDER BY codeId ASC"
        return (try? database.query(sql, map: mapRow)) ?? []
    }

    public func deleteUnreferencedCodes(defaultCodeId: Int64?) throws {
        let sql = """
        DELETE FROM code
        WHERE codeId NOT IN (
            SELECT DISTINCT assignedCodeId FROM alarm WHERE assignedCodeId IS NOT NULL
        ) AND (? IS NULL OR codeId != ?)
        """
        try database.run(sql) { s in
            s.bindInt64Nullable(1, defaultCodeId)
            s.bindInt64Nullable(2, defaultCodeId)
        }
    }

    public func deleteAllCodes() throws {
        try database.run("DELETE FROM code")
    }

    private func mapRow(_ s: SQLiteStatement) -> CodeEntity {
        CodeEntity(
            codeId: s.columnInt64(0),
            value: s.columnText(1),
            name: s.columnTextNullable(2)
        )
    }
}

// MARK: - SQLite Alarms Repository

public final class SQLiteAlarmsRepository: AlarmsRepository, @unchecked Sendable {
    private let alarmsDao: SQLiteAlarmsDao
    private let codesDao: SQLiteCodesDao
    private let publisher: ObservableBox<[Alarm]>

    public init(alarmsDao: SQLiteAlarmsDao, codesDao: SQLiteCodesDao) {
        self.alarmsDao = alarmsDao
        self.codesDao = codesDao
        self.publisher = ObservableBox([])
        self.notifyChange()
    }

    private func notifyChange() {
        let alarms = alarmsDao.getAllAlarms().map { convertAlarmEntity($0) }
        publisher.value = alarms
    }

    public func addOrEditAlarm(_ alarm: Alarm) throws -> Int64 {
        let repeatingDays: String?
        if case .days(let days) = alarm.repeatingMode {
            repeatingDays = days.map(\.rawValueString).joined(separator: ", ")
        } else {
            repeatingDays = nil
        }
        let volumePercentage: Int
        if case .custom(let percentage) = alarm.alarmVolumeMode {
            volumePercentage = percentage
        } else {
            volumePercentage = 0
        }
        let entity = AlarmEntity(
            alarmId: alarm.alarmId,
            alarmHourOfDay: alarm.alarmHourOfDay,
            alarmMinute: alarm.alarmMinute,
            isAlarmEnabled: alarm.isAlarmEnabled,
            isAlarmRunning: alarm.isAlarmRunning,
            nextAlarmTimeInMillis: alarm.nextAlarmTimeInMillis,
            repeatingAlarmDays: repeatingDays,
            numberOfSnoozes: alarm.snoozeConfig.snoozeMode.numberOfSnoozes,
            snoozeDurationInMinutes: alarm.snoozeConfig.snoozeMode.snoozeDurationInMinutes,
            numberOfSnoozesLeft: alarm.snoozeConfig.numberOfSnoozesLeft,
            isAlarmSnoozed: alarm.snoozeConfig.isAlarmSnoozed,
            nextSnoozedAlarmTimeInMillis: alarm.snoozeConfig.nextSnoozedAlarmTimeInMillis,
            ringtone: alarm.ringtone.rawValue,
            customRingtoneUriString: alarm.customRingtoneUriString,
            alarmVolumePercentage: volumePercentage,
            vibrationIntensityPercentage: alarm.vibrationIntensityPercentage,
            isUsingCode: alarm.isUsingCode,
            assignedCodeId: alarm.assignedCode?.codeId,
            isOpenCodeLinkEnabled: alarm.isOpenCodeLinkEnabled,
            cancelLockDurationInMinutes: alarm.cancelLockDurationInMinutes,
            isEmergencyTaskEnabled: alarm.isEmergencyTaskEnabled,
            alarmLabel: alarm.alarmLabel,
            gentleWakeUpDurationInSeconds: alarm.gentleWakeUpDurationInSeconds,
            temporaryMuteDurationInSeconds: alarm.temporaryMuteDurationInSeconds,
            skipAlarmUntilTimeInMillis: alarm.skipAlarmUntilTimeInMillis
        )
        let upserted = try alarmsDao.upsertAlarm(entity)
        notifyChange()
        return upserted > 0 ? upserted : alarm.alarmId
    }

    public func setAlarmEnabled(alarmId: Int64, enabled: Bool) throws {
        guard var entity = alarmsDao.getAlarm(alarmId: alarmId) else { return }
        entity.isAlarmEnabled = enabled
        _ = try alarmsDao.upsertAlarm(entity)
        notifyChange()
    }

    public func setAlarmRunning(alarmId: Int64, running: Bool) throws {
        guard var entity = alarmsDao.getAlarm(alarmId: alarmId) else { return }
        entity.isAlarmRunning = running
        _ = try alarmsDao.upsertAlarm(entity)
        notifyChange()
    }

    public func setAlarmSnoozed(alarmId: Int64, snoozed: Bool) throws {
        guard var entity = alarmsDao.getAlarm(alarmId: alarmId) else { return }
        entity.isAlarmSnoozed = snoozed
        if !snoozed {
            entity.nextSnoozedAlarmTimeInMillis = nil
        }
        _ = try alarmsDao.upsertAlarm(entity)
        notifyChange()
    }

    public func setSkipNextAlarm(alarmId: Int64, skip: Bool) throws {
        guard var entity = alarmsDao.getAlarm(alarmId: alarmId) else { return }
        entity.skipAlarmUntilTimeInMillis = skip ? entity.nextAlarmTimeInMillis : nil
        _ = try alarmsDao.upsertAlarm(entity)
        notifyChange()
    }

    public func setAvailableSnoozes(alarmId: Int64, availableSnoozes: Int) throws {
        guard var entity = alarmsDao.getAlarm(alarmId: alarmId) else { return }
        entity.numberOfSnoozesLeft = availableSnoozes
        _ = try alarmsDao.upsertAlarm(entity)
        notifyChange()
    }

    public func setAlarmRingtoneUri(alarmId: Int64, uri: String?) throws {
        guard var entity = alarmsDao.getAlarm(alarmId: alarmId) else { return }
        entity.customRingtoneUriString = uri
        _ = try alarmsDao.upsertAlarm(entity)
        notifyChange()
    }

    public func setAlarmRingtone(alarmId: Int64, ringtone: Alarm.Ringtone) throws {
        guard var entity = alarmsDao.getAlarm(alarmId: alarmId) else { return }
        entity.ringtone = ringtone.rawValue
        _ = try alarmsDao.upsertAlarm(entity)
        notifyChange()
    }

    public func getAlarm(alarmId: Int64) -> Alarm? {
        alarmsDao.getAlarm(alarmId: alarmId).map { convertAlarmEntity($0) }
    }

    public func getAlarmPublisher(alarmId: Int64) -> AnyPublisher<Alarm?, Never> {
        getAllAlarmsPublisher()
            .map { $0.first { $0.alarmId == alarmId } }
            .eraseToAnyPublisher()
    }

    public func getAllAlarms() -> [Alarm] {
        alarmsDao.getAllAlarms().map { convertAlarmEntity($0) }
    }

    public func getAllAlarmsPublisher() -> AnyPublisher<[Alarm], Never> {
        publisher.publisher
    }

    public func deleteAlarm(alarmId: Int64) throws {
        try alarmsDao.deleteAlarm(alarmId: alarmId)
        notifyChange()
    }

    public func convertAlarmEntity(_ entity: AlarmEntity) -> Alarm {
        let repeatingMode: Alarm.RepeatingMode
        if let daysString = entity.repeatingAlarmDays, !daysString.isEmpty {
            let days = daysString
                .components(separatedBy: ", ")
                .compactMap { DayOfWeek.fromStorageName($0) }
            repeatingMode = .days(days)
        } else {
            repeatingMode = .once
        }

        let ringtone = Alarm.Ringtone(rawValue: entity.ringtone) ?? .gentleGuitar
        let volumeMode: Alarm.AlarmVolumeMode = entity.alarmVolumePercentage < 10
            ? .system
            : .custom(volumePercentage: entity.alarmVolumePercentage)

        let resolvedCode: Code? = entity.assignedCodeId.flatMap { id in
            codesDao.getCode(codeId: id).map { Code(codeId: $0.codeId, value: $0.value, name: $0.name) }
        }

        return Alarm(
            alarmId: entity.alarmId,
            alarmHourOfDay: entity.alarmHourOfDay,
            alarmMinute: entity.alarmMinute,
            isAlarmEnabled: entity.isAlarmEnabled,
            isAlarmRunning: entity.isAlarmRunning,
            repeatingMode: repeatingMode,
            nextAlarmTimeInMillis: entity.nextAlarmTimeInMillis,
            snoozeConfig: Alarm.SnoozeConfig(
                snoozeMode: Alarm.SnoozeMode(
                    numberOfSnoozes: entity.numberOfSnoozes,
                    snoozeDurationInMinutes: entity.snoozeDurationInMinutes
                ),
                numberOfSnoozesLeft: entity.numberOfSnoozesLeft,
                isAlarmSnoozed: entity.isAlarmSnoozed,
                nextSnoozedAlarmTimeInMillis: entity.nextSnoozedAlarmTimeInMillis
            ),
            ringtone: ringtone,
            customRingtoneUriString: entity.customRingtoneUriString,
            alarmVolumeMode: volumeMode,
            vibrationIntensityPercentage: entity.vibrationIntensityPercentage,
            isUsingCode: entity.isUsingCode,
            assignedCode: resolvedCode,
            isOpenCodeLinkEnabled: entity.isOpenCodeLinkEnabled,
            cancelLockDurationInMinutes: entity.cancelLockDurationInMinutes,
            isEmergencyTaskEnabled: entity.isEmergencyTaskEnabled,
            alarmLabel: entity.alarmLabel,
            gentleWakeUpDurationInSeconds: entity.gentleWakeUpDurationInSeconds,
            temporaryMuteDurationInSeconds: entity.temporaryMuteDurationInSeconds,
            skipAlarmUntilTimeInMillis: entity.skipAlarmUntilTimeInMillis
        )
    }
}

public extension DayOfWeek {
    var rawValueString: String {
        switch self {
        case .monday: return "MONDAY"
        case .tuesday: return "TUESDAY"
        case .wednesday: return "WEDNESDAY"
        case .thursday: return "THURSDAY"
        case .friday: return "FRIDAY"
        case .saturday: return "SATURDAY"
        case .sunday: return "SUNDAY"
        }
    }

    static func fromStorageName(_ name: String) -> DayOfWeek? {
        switch name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "MONDAY": return .monday
        case "TUESDAY": return .tuesday
        case "WEDNESDAY": return .wednesday
        case "THURSDAY": return .thursday
        case "FRIDAY": return .friday
        case "SATURDAY": return .saturday
        case "SUNDAY": return .sunday
        default: return nil
        }
    }
}

// MARK: - SQLite Codes Repository

public final class SQLiteCodesRepository: CodesRepository, @unchecked Sendable {
    private let codesDao: SQLiteCodesDao
    private let preferences: UserDataRepository
    private let codesPublisher: ObservableBox<[Code]>

    public init(codesDao: SQLiteCodesDao, preferences: UserDataRepository) {
        self.codesDao = codesDao
        self.preferences = preferences
        self.codesPublisher = ObservableBox([])
        notifyChange()
    }

    private func notifyChange() {
        codesPublisher.value = codesDao.getAllCodes().map { $0.toDomain() }
    }

    public func getCodes() -> [Code] {
        codesDao.getAllCodes().map { $0.toDomain() }
    }

    public func getCodesPublisher() -> AnyPublisher<[Code], Never> {
        codesPublisher.publisher
    }

    public func getCode(codeId: Int64) -> Code? {
        codesDao.getCode(codeId: codeId)?.toDomain()
    }

    public func getCodePublisher(codeId: Int64) -> AnyPublisher<Code?, Never> {
        codesPublisher.publisher
            .map { list in list.first { $0.codeId == codeId } }
            .eraseToAnyPublisher()
    }

    public func findOrCreateCode(value: String) throws -> Int64 {
        let inserted = try codesDao.insertCode(CodeEntity(codeId: 0, value: value, name: nil))
        notifyChange()
        if inserted != -1 {
            return inserted
        }
        return codesDao.getCodeByValue(value: value)?.codeId ?? 0
    }

    public func updateCodeName(codeId: Int64, name: String?) throws {
        guard var existing = codesDao.getCode(codeId: codeId) else { return }
        existing.name = name
        try codesDao.updateCode(existing)
        notifyChange()
    }

    public func getDefaultAlarmCode() -> Code? {
        guard let id = preferences.getDefaultAlarmCodeId() else { return nil }
        return codesDao.getCode(codeId: id)?.toDomain()
    }

    public func getDefaultAlarmCodePublisher() -> AnyPublisher<Code?, Never> {
        Publishers.CombineLatest(
            codesPublisher.publisher,
            preferences.defaultAlarmCodeIdPublisher
        )
        .map { codes, defaultId in
            guard let defaultId else { return nil }
            return codes.first { $0.codeId == defaultId }
        }
        .eraseToAnyPublisher()
    }

    public func setDefaultAlarmCode(value: String?, name: String?) throws {
        if let value {
            let id = try findOrCreateCode(value: value)
            if let name {
                try updateCodeName(codeId: id, name: name)
            }
            preferences.setDefaultAlarmCodeId(id)
        } else {
            preferences.setDefaultAlarmCodeId(nil)
        }
        try cleanupUnreferencedCodes()
    }

    public func setDefaultAlarmCodeById(codeId: Int64?) throws {
        preferences.setDefaultAlarmCodeId(codeId)
        try cleanupUnreferencedCodes()
    }

    public func cleanupUnreferencedCodes() throws {
        let defaultCodeId = preferences.getDefaultAlarmCodeId()
        try codesDao.deleteUnreferencedCodes(defaultCodeId: defaultCodeId)
        notifyChange()
    }

    public func migrateLegacyDefaultAlarmCode() throws {
        if preferences.getHasMigratedDefaultAlarmCode() { return }
        if let legacyValue = preferences.getLegacyDefaultAlarmCodeValue() {
            let codeId = try findOrCreateCode(value: legacyValue)
            preferences.setDefaultAlarmCodeId(codeId)
            preferences.clearLegacyDefaultAlarmCode()
        }
        preferences.setHasMigratedDefaultAlarmCode(migrated: true)
    }
}

private extension CodeEntity {
    func toDomain() -> Code {
        Code(codeId: codeId, value: value, name: name)
    }
}

// MARK: - SQLite Preferences & UserDataRepository

public final class SQLiteUserDataRepository: UserDataRepository, @unchecked Sendable {
    private let database: QRAlarmDatabase

    private let introductionFinishedBox = ObservableBox(false)
    private let optimizationGuideStateBox = ObservableBox(OptimizationGuideState.none)
    private let temporaryScannedCodeBox = ObservableBox<String?>(nil)
    private let alarmMissedDetectedBox = ObservableBox(false)
    private let nextRatePromptTimeBox = ObservableBox<Int64?>(nil)
    private let emergencySliderRangeBox = ObservableBox<ClosedRange<Int>>(0...100)
    private let emergencyRequiredMatchesBox = ObservableBox(AlarmConstants.emergencyDefaultRequiredMatches)
    private let emergencyDisableRepeatingBox = ObservableBox(true)
    private let themeBox = ObservableBox(Theme.default)
    private let whatsNewVersionBox = ObservableBox<Int?>(nil)
    private let defaultAlarmCodeIdBox = ObservableBox<Int64?>(nil)

    public init(database: QRAlarmDatabase) {
        self.database = database
        loadAll()
    }

    private func loadAll() {
        introductionFinishedBox.value = getBool("introductionFinished") ?? false
        if let stateRaw = getString("optimizationGuideState"),
           let state = OptimizationGuideState(rawValue: stateRaw) {
            optimizationGuideStateBox.value = state
        }
        temporaryScannedCodeBox.value = getString("temporaryScannedCode")
        alarmMissedDetectedBox.value = getBool("alarmMissedDetected") ?? false
        if let rate = getString("nextRatePromptTimeInMillis"), let val = Int64(rate) {
            nextRatePromptTimeBox.value = val
        }
        if let minStr = getString("emergencySliderMin"),
           let maxStr = getString("emergencySliderMax"),
           let minVal = Int(minStr),
           let maxVal = Int(maxStr),
           minVal <= maxVal {
            emergencySliderRangeBox.value = minVal...maxVal
        }
        if let matchesStr = getString("emergencyRequiredMatches"), let matches = Int(matchesStr) {
            emergencyRequiredMatchesBox.value = matches
        }
        if let disable = getBool("emergencyDisableRepeatingAlarms") {
            emergencyDisableRepeatingBox.value = disable
        }
        if let themeRaw = getString("theme"), let theme = Theme(rawValue: themeRaw) {
            themeBox.value = theme
        }
        if let versionStr = getString("whatsNewLastShownVersionCode"), let version = Int(versionStr) {
            whatsNewVersionBox.value = version
        }
        if let defaultIdStr = getString("defaultAlarmCodeId"), let defaultId = Int64(defaultIdStr) {
            defaultAlarmCodeIdBox.value = defaultId
        }
    }

    private func getString(_ key: String) -> String? {
        (try? database.query("SELECT value FROM preferences WHERE key = ? LIMIT 1", bind: { $0.bindText(1, key) }, map: { $0.columnTextNullable(0) }))?.first ?? nil
    }

    private func setString(_ key: String, _ value: String?) {
        if let value {
            let sql = "INSERT INTO preferences (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value"
            try? database.run(sql) { s in
                s.bindText(1, key)
                s.bindText(2, value)
            }
        } else {
            try? database.run("DELETE FROM preferences WHERE key = ?") { $0.bindText(1, key) }
        }
    }

    private func getBool(_ key: String) -> Bool? {
        guard let s = getString(key) else { return nil }
        return s == "true" || s == "1"
    }

    private func setBool(_ key: String, _ value: Bool) {
        setString(key, value ? "true" : "false")
    }

    public func setIntroductionFinished(finished: Bool) {
        setBool("introductionFinished", finished)
        introductionFinishedBox.value = finished
    }

    public var isIntroductionFinished: Bool { introductionFinishedBox.value }
    public var isIntroductionFinishedPublisher: AnyPublisher<Bool, Never> { introductionFinishedBox.publisher }

    public func setOptimizationGuideState(state: OptimizationGuideState) {
        setString("optimizationGuideState", state.rawValue)
        optimizationGuideStateBox.value = state
    }

    public var optimizationGuideState: OptimizationGuideState { optimizationGuideStateBox.value }
    public var optimizationGuideStatePublisher: AnyPublisher<OptimizationGuideState, Never> { optimizationGuideStateBox.publisher }

    public func setTemporaryScannedCode(code: String?) {
        setString("temporaryScannedCode", code)
        temporaryScannedCodeBox.value = code
    }

    public var temporaryScannedCode: String? { temporaryScannedCodeBox.value }
    public var temporaryScannedCodePublisher: AnyPublisher<String?, Never> { temporaryScannedCodeBox.publisher }

    public func setAlarmMissedDetected(detected: Bool) {
        setBool("alarmMissedDetected", detected)
        alarmMissedDetectedBox.value = detected
    }

    public var isAlarmMissedDetected: Bool { alarmMissedDetectedBox.value }
    public var isAlarmMissedDetectedPublisher: AnyPublisher<Bool, Never> { alarmMissedDetectedBox.publisher }

    public func setNextRatePromptTimeInMillis(promptTime: Int64) {
        setString("nextRatePromptTimeInMillis", String(promptTime))
        nextRatePromptTimeBox.value = promptTime
    }

    public var nextRatePromptTimeInMillis: Int64? { nextRatePromptTimeBox.value }
    public var nextRatePromptTimeInMillisPublisher: AnyPublisher<Int64?, Never> { nextRatePromptTimeBox.publisher }

    public func setEmergencySliderRange(range: ClosedRange<Int>) {
        setString("emergencySliderMin", String(range.lowerBound))
        setString("emergencySliderMax", String(range.upperBound))
        emergencySliderRangeBox.value = range
    }

    public var emergencySliderRange: ClosedRange<Int> { emergencySliderRangeBox.value }
    public var emergencySliderRangePublisher: AnyPublisher<ClosedRange<Int>, Never> { emergencySliderRangeBox.publisher }

    public func setEmergencyRequiredMatches(matches: Int) {
        setString("emergencyRequiredMatches", String(matches))
        emergencyRequiredMatchesBox.value = matches
    }

    public var emergencyRequiredMatches: Int { emergencyRequiredMatchesBox.value }
    public var emergencyRequiredMatchesPublisher: AnyPublisher<Int, Never> { emergencyRequiredMatchesBox.publisher }

    public func setEmergencyDisableRepeatingAlarms(disable: Bool) {
        setBool("emergencyDisableRepeatingAlarms", disable)
        emergencyDisableRepeatingBox.value = disable
    }

    public var isEmergencyDisableRepeatingAlarmsEnabled: Bool { emergencyDisableRepeatingBox.value }
    public var isEmergencyDisableRepeatingAlarmsEnabledPublisher: AnyPublisher<Bool, Never> { emergencyDisableRepeatingBox.publisher }

    public func setTheme(theme: Theme) {
        setString("theme", theme.rawValue)
        themeBox.value = theme
    }

    public var theme: Theme { themeBox.value }
    public var themePublisher: AnyPublisher<Theme, Never> { themeBox.publisher }

    public func setWhatsNewLastShownVersionCode(versionCode: Int) {
        setString("whatsNewLastShownVersionCode", String(versionCode))
        whatsNewVersionBox.value = versionCode
    }

    public var whatsNewLastShownVersionCode: Int? { whatsNewVersionBox.value }
    public var whatsNewLastShownVersionCodePublisher: AnyPublisher<Int?, Never> { whatsNewVersionBox.publisher }

    public func getDefaultAlarmCodeId() -> Int64? { defaultAlarmCodeIdBox.value }
    public func setDefaultAlarmCodeId(_ id: Int64?) {
        setString("defaultAlarmCodeId", id.map(String.init))
        defaultAlarmCodeIdBox.value = id
    }
    public var defaultAlarmCodeIdPublisher: AnyPublisher<Int64?, Never> { defaultAlarmCodeIdBox.publisher }

    public func getHasMigratedDefaultAlarmCode() -> Bool {
        getBool("hasMigratedDefaultAlarmCode") ?? false
    }

    public func setHasMigratedDefaultAlarmCode(migrated: Bool) {
        setBool("hasMigratedDefaultAlarmCode", migrated)
    }

    public func getLegacyDefaultAlarmCodeValue() -> String? {
        getString("legacyDefaultAlarmCodeValue")
    }

    public func clearLegacyDefaultAlarmCode() {
        setString("legacyDefaultAlarmCodeValue", nil)
    }
}

// MARK: - SQLite Backup Repository

public final class SQLiteBackupRepository: BackupRepository {
    private let alarmsDao: SQLiteAlarmsDao
    private let codesDao: SQLiteCodesDao

    public init(alarmsDao: SQLiteAlarmsDao, codesDao: SQLiteCodesDao) {
        self.alarmsDao = alarmsDao
        self.codesDao = codesDao
    }

    public func readAlarmsForBackup() -> [BackupAlarm] {
        alarmsDao.getAllAlarms().map { $0.toBackupAlarm() }
    }

    public func readCodesForBackup() -> [BackupCode] {
        codesDao.getAllCodes().map { $0.toBackupCode() }
    }

    public func getAllAlarmIds() -> [Int64] {
        alarmsDao.getAllAlarms().map(\.alarmId)
    }

    public func replaceAll(codes: [BackupCode], alarms: [BackupAlarm]) throws -> RestoreIdMappings {
        try alarmsDao.deleteAllAlarms()
        try codesDao.deleteAllCodes()

        var codeIdMap: [Int64: Int64] = [:]
        for code in codes {
            let newId = try codesDao.insertCode(code.toCodeEntity())
            if newId > 0 {
                codeIdMap[code.codeId] = newId
            }
        }

        var alarmIdMap: [Int64: Int64] = [:]
        for alarm in alarms {
            let mappedCodeId = alarm.assignedCodeId.flatMap { codeIdMap[$0] }
            let entity = alarm.toAlarmEntity(assignedCodeId: mappedCodeId)
            let newAlarmId = try alarmsDao.upsertAlarm(entity)
            if newAlarmId > 0 {
                alarmIdMap[alarm.alarmId] = newAlarmId
            }
        }

        return RestoreIdMappings(alarmIdMap: alarmIdMap, codeIdMap: codeIdMap)
    }
}

// MARK: - File AlarmRingtoneStorage

public final class FileAlarmRingtoneStorage: AlarmRingtoneStorage {
    private let storageDirectory: URL
    private let legacyDirectory: URL
    private let fileManager: FileManager

    public init(
        storageDirectory: URL? = nil,
        legacyDirectory: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        let base = storageDirectory ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        self.storageDirectory = base.appendingPathComponent("AlarmRingtones", isDirectory: true)
        let legacyBase = legacyDirectory ?? base.appendingPathComponent("LegacyAlarmRingtones", isDirectory: true)
        self.legacyDirectory = legacyBase
        try? fileManager.createDirectory(at: self.storageDirectory, withIntermediateDirectories: true)
    }

    private func ringtoneURL(alarmId: Int64) -> URL {
        storageDirectory.appendingPathComponent("\(alarmId)")
    }

    private func legacyURL(alarmId: Int64) -> URL {
        legacyDirectory.appendingPathComponent("\(alarmId)")
    }

    private func existingURL(alarmId: Int64) -> URL? {
        let primary = ringtoneURL(alarmId: alarmId)
        if fileManager.fileExists(atPath: primary.path) { return primary }
        let legacy = legacyURL(alarmId: alarmId)
        if fileManager.fileExists(atPath: legacy.path) { return legacy }
        return nil
    }

    public func saveContentUriForAlarm(contentUriString: String, alarmId: Int64) throws -> String {
        guard let url = URL(string: contentUriString) else {
            throw NSError(domain: "AlarmRingtoneStorage", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid URI"])
        }
        let data = try Data(contentsOf: url)
        let target = ringtoneURL(alarmId: alarmId)
        try data.write(to: target, options: .atomic)
        deleteLegacyFile(alarmId: alarmId)
        return target.absoluteString
    }

    public func duplicateForAlarm(sourceAlarmId: Int64, newAlarmId: Int64) -> String? {
        guard let sourceURL = existingURL(alarmId: sourceAlarmId) else { return nil }
        let targetURL = ringtoneURL(alarmId: newAlarmId)
        do {
            if fileManager.fileExists(atPath: targetURL.path) {
                try fileManager.removeItem(at: targetURL)
            }
            try fileManager.copyItem(at: sourceURL, to: targetURL)
            return targetURL.absoluteString
        } catch {
            return nil
        }
    }

    public func openForAlarm(alarmId: Int64) -> Data? {
        guard let url = existingURL(alarmId: alarmId) else { return nil }
        return try? Data(contentsOf: url)
    }

    public func writeForAlarm(alarmId: Int64, data: Data) -> String? {
        let target = ringtoneURL(alarmId: alarmId)
        do {
            try data.write(to: target, options: .atomic)
            deleteLegacyFile(alarmId: alarmId)
            return target.absoluteString
        } catch {
            return nil
        }
    }

    public func deleteForAlarm(alarmId: Int64) {
        let primary = ringtoneURL(alarmId: alarmId)
        if fileManager.fileExists(atPath: primary.path) {
            try? fileManager.removeItem(at: primary)
        }
        deleteLegacyFile(alarmId: alarmId)
    }

    public func exists(alarmId: Int64) -> Bool {
        existingURL(alarmId: alarmId) != nil
    }

    public func migrateToDeviceProtectedStorage(alarmId: Int64) -> String? {
        let primary = ringtoneURL(alarmId: alarmId)
        if fileManager.fileExists(atPath: primary.path) {
            deleteLegacyFile(alarmId: alarmId)
            return primary.absoluteString
        }
        let legacy = legacyURL(alarmId: alarmId)
        guard fileManager.fileExists(atPath: legacy.path) else { return nil }
        do {
            try fileManager.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
            try fileManager.copyItem(at: legacy, to: primary)
            try? fileManager.removeItem(at: legacy)
            return primary.absoluteString
        } catch {
            return nil
        }
    }

    private func deleteLegacyFile(alarmId: Int64) {
        let legacy = legacyURL(alarmId: alarmId)
        if legacy != ringtoneURL(alarmId: alarmId), fileManager.fileExists(atPath: legacy.path) {
            try? fileManager.removeItem(at: legacy)
        }
    }
}
