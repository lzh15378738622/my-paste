import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(
    OpaquePointer(bitPattern: -1),
    to: sqlite3_destructor_type.self
)

struct SQLError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// 极简 SQLite 封装(仅本项目内部使用)。
final class SQLDatabase {
    private var db: OpaquePointer?

    init(path: String) throws {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK, handle != nil else {
            let msg = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            if handle != nil { sqlite3_close(handle) }
            throw SQLError(message: "无法打开数据库 \(path): \(msg)")
        }
        db = handle
    }

    deinit {
        sqlite3_close(db)
    }

    var lastErrorMessage: String {
        db.map { String(cString: sqlite3_errmsg($0)) } ?? "database closed"
    }

    var lastInsertRowID: Int64 {
        sqlite3_last_insert_rowid(db)
    }

    func execute(_ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &err) == SQLITE_OK else {
            let msg = err.map { String(cString: $0) } ?? lastErrorMessage
            sqlite3_free(err)
            throw SQLError(message: msg)
        }
    }

    func prepare(_ sql: String) throws -> SQLStatement {
        try SQLStatement(db: db, sql: sql)
    }
}

final class SQLStatement {
    private let stmt: OpaquePointer?

    init(db: OpaquePointer?, sql: String) throws {
        var s: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK, s != nil else {
            throw SQLError(message: "prepare 失败: \(sql) — \(db.map { String(cString: sqlite3_errmsg($0)) } ?? "no db")")
        }
        stmt = s
    }

    deinit {
        sqlite3_finalize(stmt)
    }

    /// 返回 true 表示还有一行数据。
    @discardableResult
    func step() throws -> Bool {
        let rc = sqlite3_step(stmt)
        if rc == SQLITE_ROW { return true }
        if rc == SQLITE_DONE { return false }
        throw SQLError(message: "step 失败: rc=\(rc)")
    }

    func reset() {
        sqlite3_reset(stmt)
        sqlite3_clear_bindings(stmt)
    }

    // MARK: - 绑定(序号从 1 开始)

    func bind(_ idx: Int32, text: String?) {
        guard let text else {
            sqlite3_bind_null(stmt, idx)
            return
        }
        text.withCString { cstr in
            _ = sqlite3_bind_text(stmt, idx, cstr, -1, sqliteTransient)
        }
    }

    func bind(_ idx: Int32, int value: Int64?) {
        guard let value else {
            sqlite3_bind_null(stmt, idx)
            return
        }
        sqlite3_bind_int64(stmt, idx, value)
    }

    func bind(_ idx: Int32, double value: Double?) {
        guard let value else {
            sqlite3_bind_null(stmt, idx)
            return
        }
        sqlite3_bind_double(stmt, idx, value)
    }

    // MARK: - 读取列(序号从 0 开始)

    func text(_ idx: Int32) -> String? {
        sqlite3_column_text(stmt, idx).map { String(cString: $0) }
    }

    func int64(_ idx: Int32) -> Int64 {
        sqlite3_column_int64(stmt, idx)
    }

    func double(_ idx: Int32) -> Double {
        sqlite3_column_double(stmt, idx)
    }
}
