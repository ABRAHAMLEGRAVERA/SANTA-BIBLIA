import Foundation
import SQLite3

let SQLITE_TRANSIENT_DESTRUCTOR = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum SQLiteError: Error, LocalizedError {
    case openFailed(String)
    case prepareFailed(String)
    case stepFailed(String)

    var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "Error al abrir SQLite: \(msg)"
        case .prepareFailed(let msg): return "Error al preparar consulta SQL: \(msg)"
        case .stepFailed(let msg): return "Error al ejecutar consulta SQL: \(msg)"
        }
    }
}

final class SQLiteStatement {
    private let stmt: OpaquePointer

    init(_ stmt: OpaquePointer) {
        self.stmt = stmt
    }

    deinit {
        sqlite3_finalize(stmt)
    }

    func bindText(_ index: Int32, _ value: String) {
        value.withCString { cStr in
            sqlite3_bind_text(stmt, index, cStr, -1, SQLITE_TRANSIENT_DESTRUCTOR)
        }
    }

    func bindOptionalText(_ index: Int32, _ value: String?) {
        if let v = value {
            bindText(index, v)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    func bindInt(_ index: Int32, _ value: Int) {
        sqlite3_bind_int64(stmt, index, Int64(value))
    }

    func bindOptionalInt(_ index: Int32, _ value: Int?) {
        if let v = value {
            sqlite3_bind_int64(stmt, index, Int64(v))
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    func bindDouble(_ index: Int32, _ value: Double) {
        sqlite3_bind_double(stmt, index, value)
    }

    func step() -> Int32 {
        sqlite3_step(stmt)
    }

    func reset() {
        sqlite3_reset(stmt)
        sqlite3_clear_bindings(stmt)
    }

    func columnInt(_ index: Int32) -> Int {
        Int(sqlite3_column_int64(stmt, index))
    }

    func columnOptionalInt(_ index: Int32) -> Int? {
        if sqlite3_column_type(stmt, index) == SQLITE_NULL {
            return nil
        }
        return Int(sqlite3_column_int64(stmt, index))
    }

    func columnDouble(_ index: Int32) -> Double {
        sqlite3_column_double(stmt, index)
    }

    func columnText(_ index: Int32) -> String {
        guard let cStr = sqlite3_column_text(stmt, index) else {
            return ""
        }
        return String(cString: cStr)
    }

    func columnOptionalText(_ index: Int32) -> String? {
        if sqlite3_column_type(stmt, index) == SQLITE_NULL {
            return nil
        }
        guard let cStr = sqlite3_column_text(stmt, index) else {
            return nil
        }
        return String(cString: cStr)
    }
}

final class SQLiteConnection {
    private var db: OpaquePointer?
    private let queue: DispatchQueue

    init(path: String, readOnly: Bool, queueLabel: String) throws {
        self.queue = DispatchQueue(label: queueLabel, qos: .userInitiated)
        let flags = readOnly
            ? (SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX)
            : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX)

        var handle: OpaquePointer?
        let rc = sqlite3_open_v2(path, &handle, flags, nil)
        guard rc == SQLITE_OK, let validHandle = handle else {
            let msg = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Código \(rc)"
            if let h = handle { sqlite3_close(h) }
            throw SQLiteError.openFailed(msg)
        }
        self.db = validHandle

        // Espera hasta 3 s si otra conexión (p. ej. la de importación) tiene el bloqueo, en vez de fallar al instante
        sqlite3_busy_timeout(validHandle, 3000)
        // Optimización de caché para iPad Air 2 (2 GB RAM): ~2 MB por conexión
        sqlite3_exec(validHandle, "PRAGMA cache_size = -2048;", nil, nil, nil)
        if !readOnly {
            sqlite3_exec(validHandle, "PRAGMA journal_mode = WAL;", nil, nil, nil)
            sqlite3_exec(validHandle, "PRAGMA synchronous = NORMAL;", nil, nil, nil)
        }
    }

    deinit {
        if let db = db {
            sqlite3_close_v2(db)
        }
    }

    func sync<T>(_ work: (OpaquePointer) throws -> T) rethrows -> T {
        try queue.sync {
            guard let db = self.db else {
                fatalError("Conexión SQLite cerrada")
            }
            return try work(db)
        }
    }

    func execute(_ sql: String) throws {
        try sync { db in
            var errMsg: UnsafeMutablePointer<CChar>?
            let rc = sqlite3_exec(db, sql, nil, nil, &errMsg)
            if rc != SQLITE_OK {
                let msg = errMsg.map { String(cString: $0) } ?? "SQLite error \(rc)"
                if let e = errMsg { sqlite3_free(e) }
                throw SQLiteError.stepFailed(msg)
            }
        }
    }

    func prepare(in db: OpaquePointer, sql: String) throws -> SQLiteStatement {
        var stmt: OpaquePointer?
        let rc = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        guard rc == SQLITE_OK, let validStmt = stmt else {
            let msg = String(cString: sqlite3_errmsg(db))
            throw SQLiteError.prepareFailed(msg)
        }
        return SQLiteStatement(validStmt)
    }

    func transaction(_ block: (OpaquePointer) throws -> Void) throws {
        try sync { db in
            var errMsg: UnsafeMutablePointer<CChar>?
            if sqlite3_exec(db, "BEGIN IMMEDIATE TRANSACTION;", nil, nil, &errMsg) != SQLITE_OK {
                let msg = errMsg.map { String(cString: $0) } ?? "BEGIN failed"
                if let e = errMsg { sqlite3_free(e) }
                throw SQLiteError.stepFailed(msg)
            }
            do {
                try block(db)
                if sqlite3_exec(db, "COMMIT;", nil, nil, &errMsg) != SQLITE_OK {
                    let msg = errMsg.map { String(cString: $0) } ?? "COMMIT failed"
                    if let e = errMsg { sqlite3_free(e) }
                    throw SQLiteError.stepFailed(msg)
                }
            } catch {
                sqlite3_exec(db, "ROLLBACK;", nil, nil, nil)
                throw error
            }
        }
    }
}
