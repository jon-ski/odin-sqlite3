package sqlite3

import db "./bindings"
import "base:runtime"
import "core:log"
import "core:strings"

conn :: db.sqlite3
stmt :: db.sqlite3_stmt

result_code :: enum {
	Allocator_Error = -2,
	Undefined       = -1,
	Ok              = 0,
	Row             = 100,
	Done            = 101,
	Error           = 1,
	Busy            = 5,
	Constraint      = 19,
	Misuse          = 21,
}

// no allocation with cstring
errmsg :: proc(conn: ^conn) -> cstring {
	return db.sqlite3_errmsg(conn)
}

// errmsg_result :: proc(conn: ^conn, code: result_code) -> string {
// 	return fmt.aprintf("[%q]: %s", code, db.sqlite3_errmsg(conn))
// }

create_connection :: proc(path: string) -> (^conn, result_code) {
	cs, err := strings.clone_to_cstring(path)
	defer delete(cs)
	if err != .None {
		log.errorf("failed to allocate cstring: %v", err)
		return nil, .Allocator_Error
	}
	conn: ^conn
	result := result_code(db.sqlite3_open(cs, &conn))
	if result != .Ok {
		log.errorf("failed to open db: [%v] %s", result, errmsg(conn))
		// open may still allocate a handle on failure; caller must close
		return conn, result
	}
	return conn, .Ok
}

// sqlite3_close frees the handle. No manual free
destroy_connection :: proc(conn: ^conn) -> result_code {
	return result_code(db.sqlite3_close(conn))
}

// caller owns cstring lifetime (no clone). pass sql_len = -1 for null terminated.
// Cheapest in hot paths / prepared-once loops.
prepare_cstr :: proc(conn: ^conn, sql: cstring, sql_len: i32 = -1) -> (^stmt, result_code) {
	stmt: ^stmt
	result := db.sqlite3_prepare_v2(conn, sql, sql_len, &stmt, nil)
	return stmt, result_code(result)
}

prepare_v2 :: proc(conn: ^conn, sql: string) -> (^stmt, result_code) {
	cs, err := strings.clone_to_cstring(sql)
	defer delete(cs)
	if err != .None {
		log.errorf("failed to allocate cstring: %v", err)
		return nil, .Allocator_Error
	}
	return prepare_cstr(conn, cs, i32(len(cs)))
}

step :: proc(stmt: ^stmt) -> result_code {
	return result_code(db.sqlite3_step(stmt))
}

reset :: proc(stmt: ^stmt) -> result_code {
	return result_code(db.sqlite3_reset(stmt))
}

clear_bindings :: proc(stmt: ^stmt) -> result_code {
	return result_code(db.sqlite3_clear_bindings(stmt))
}

finalize :: proc(stmt: ^stmt) -> result_code {
	return result_code(db.sqlite3_finalize(stmt))
}


// SQLite-owned cstring, no allocation
sql :: proc(stmt: ^stmt) -> cstring {
	return db.sqlite3_sql(stmt)
}

exec_callback_c :: #type proc "c" (
	vd: rawptr,
	ncol: i32,
	text: [^]cstring,
	name: [^]cstring,
) -> i32

exec :: proc(
	conn: ^conn,
	sql: cstring,
	callback: exec_callback_c = nil,
	argv: rawptr = nil,
	errmsg: ^cstring = nil,
) -> result_code {
	return result_code(db.sqlite3_exec(conn, sql, callback, argv, errmsg))
}


column_count :: proc(stmt: ^stmt) -> i32 {
	return db.sqlite3_column_count(stmt)
}


column_int :: proc(stmt: ^stmt, col: i32) -> i32 {
	return db.sqlite3_column_int(stmt, col)
}

column_int64 :: proc(stmt: ^stmt, col: i32) -> i64 {
	return db.sqlite3_column_int64(stmt, col)
}

column_text :: proc(stmt: ^stmt, col: i32) -> cstring {
	return db.sqlite3_column_text(stmt, col)
}

column_bytes :: proc(stmt: ^stmt, col: i32) -> i32 {
	return db.sqlite3_column_bytes(stmt, col)
}

column_bytes16 :: proc(stmt: ^stmt, col: i32) -> i32 {
	return db.sqlite3_column_bytes16(stmt, col)
}

column_type :: proc(stmt: ^stmt, col: i32) -> i32 {
	return db.sqlite3_column_type(stmt, col)
}

// alias bindings' sentinels — don't redefine
STATIC: db.Destructor = db.SQLITE_STATIC // sqlite won't copy; caller owns lifetime
TRANSIENT: db.Destructor = db.SQLITE_TRANSIENT // sqlite copies now; safe for temp buffers

bind_text :: proc(stmt: ^stmt, idx: i32, val: string, del := TRANSIENT) -> result_code {
	return result_code(db.sqlite3_bind_text(stmt, idx, cstring(raw_data(val)), i32(len(val)), del))
}

bind_blob :: proc(stmt: ^stmt, idx: i32, val: []byte, del := TRANSIENT) -> result_code {
	return result_code(db.sqlite3_bind_blob(stmt, idx, raw_data(val), i32(len(val)), del))
}

bind_int :: proc(stmt: ^stmt, idx: i32, val: i32) -> result_code {
	return result_code(db.sqlite3_bind_int(stmt, idx, val))
}

bind_int64 :: proc(stmt: ^stmt, idx: i32, val: i64) -> result_code {
	return result_code(db.sqlite3_bind_int64(stmt, idx, val))
}

bind_f64 :: proc(stmt: ^stmt, idx: i32, val: f64) -> result_code {
	return result_code(db.sqlite3_bind_double(stmt, idx, val))
}

bind_null :: proc(stmt: ^stmt, idx: i32) -> result_code {
	return result_code(db.sqlite3_bind_null(stmt, idx))
}

changes :: proc(conn: ^conn) -> i32 {
	return db.sqlite3_changes(conn)
}

// SQLite-owned cstring, valid until the statement is finalized or
// re-prepared. Do not free.
column_name :: proc(stmt: ^stmt, col: i32) -> cstring {
	return db.sqlite3_column_name(stmt, col)
}

column_double :: proc(stmt: ^stmt, col: i32) -> f64 {
	return db.sqlite3_column_double(stmt, col)
}

// SQLite-owned pointer, invalidated by the next step/reset/finalize.
// Pair with column_bytes for the length.
column_blob :: proc(stmt: ^stmt, col: i32) -> rawptr {
	return db.sqlite3_column_blob(stmt, col)
}

last_insert_rowid :: proc(conn: ^conn) -> i64 {
	return db.sqlite3_last_insert_rowid(conn)
}

bind_parameter_count :: proc(stmt: ^stmt) -> i32 {
	return db.sqlite3_bind_parameter_count(stmt)
}

