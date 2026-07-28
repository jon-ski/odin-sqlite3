package sqlite3_binding

when ODIN_OS == .Windows {
	foreign import lib "sqlite3.lib"
} else when ODIN_OS == .Linux {
	@(extra_linker_flags = "-lpthread -ldl -lm")
	foreign import lib "libsqlite3.a"
} else {
	foreign import lib "libsqlite3.a"
}

import "base:runtime"
import "core:fmt"
import "core:log"
import "core:strings"

sqlite3 :: struct {}
Database :: ^sqlite3

sqlite3_stmt :: struct {}

sqlite3_value :: struct {}
sqlite3_context :: struct {}

sqlite3_pztail :: struct {}
pztail_pointer :: distinct rawptr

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

SQLITE_OK :: 0
SQLITE_ROW :: 100
SQLITE_DONE :: 101
SQLITE_ERROR :: 1
SQLITE_BUSY :: 5
SQLITE_MISUSE :: 21

SQLITE_DENY :: 1 // Abort the SQL statement with an error
SQLITE_IGNORE :: 2 // Don't allow access, but don't generate an error

SQLITE_STATIC: Destructor = transmute(Destructor)uintptr(0) // 0 - sqlite won't copy
SQLITE_TRANSIENT: Destructor = transmute(Destructor)~uintptr(0) // -1 - sqlite copies (use for temp cstrings)

errmsg :: proc(db: ^sqlite3) -> string {
	s, err := strings.clone_from_cstring(sqlite3_errmsg(db), context.temp_allocator)
	if err != runtime.Allocator_Error.None {
		log.fatalf("allocator error: %q", err)
		return ""
	}
	return s
}

result_err_msg :: proc(db: ^sqlite3, code: result_code) -> string {
	return fmt.aprintf("[%q]: %s", code, sqlite3_errmsg(db))
}


create_connection :: proc(path: string) -> (^sqlite3, result_code) {
	db := new(sqlite3)
	s, err := strings.clone_to_cstring(path)
	defer delete(s)
	if err != .None {
		log.errorf("failed to allocate cstring: %q", err)
		return nil, .Allocator_Error
	}
	result := sqlite3_open(s, &db)
	if result != SQLITE_OK {
		log.errorf("failed to open db: [%d] %s", result, errmsg(db))
		return nil, result_code(result)
	}
	return db, .Ok
}

destroy_connection :: proc(db: ^sqlite3) -> result_code {
	result := result_code(sqlite3_close(db))
	// free(db)
	return result
}

prepare_v2 :: proc(db: ^sqlite3, sql: string) -> (^sqlite3_stmt, result_code) {
	stmt := new(sqlite3_stmt)
	cs, err := strings.clone_to_cstring(sql)
	defer delete(cs)
	if err != .None {
		log.errorf("failed to allocate cstring: %q", err)
		return stmt, .Undefined
	}
	result := sqlite3_prepare_v2(db, cs, -1, &stmt, nil)
	return stmt, result_code(result)
}

step :: proc(stmt: ^sqlite3_stmt) -> result_code {
	result := sqlite3_step(stmt)
	return result_code(result)
}

reset :: proc(stmt: ^sqlite3_stmt) -> result_code {
	return result_code(sqlite3_reset(stmt))
}

finalize :: proc(stmt: ^sqlite3_stmt) -> result_code {
	return result_code(sqlite3_finalize(stmt))
}

Destructor :: #type proc "c" (_: rawptr) // void(*)(void*) — reuse for all bind fns

@(default_calling_convention = "c")
foreign lib {
	sqlite3_open :: proc(filename: cstring, db: ^^sqlite3) -> i32 ---
	sqlite3_open_v2 :: proc(filename: cstring, db: ^^sqlite3, flags: i32, zVfs: cstring) -> i32 ---

	sqlite3_close :: proc(db: ^sqlite3) -> i32 ---
	sqlite3_close_v2 :: proc(db: ^sqlite3) -> i32 ---

	sqlite3_extended_errcode :: proc(db: ^^sqlite3) -> i32 ---
	sqlite3_errmsg :: proc(db: ^sqlite3) -> cstring ---
	sqlite3_errstr :: proc(_: i32) -> cstring ---

	sqlite3_exec :: proc(db: ^sqlite3, sql: cstring, callback: proc "c" (vd: rawptr, ncol: i32, text: [^]cstring, name: [^]cstring) -> i32, udata: rawptr, errmsg: ^cstring) -> i32 ---

	// sqlite3_prepare
	// db: Database Handle
	// zSql: SQL statement, UTF-8 encoded
	// nByte: Maximum length of zSql in bytes.
	// ppStmt: OUT - Statement handle
	// pzTail: OUT - Pointer to unused portion of zSql
	sqlite3_prepare :: proc(db: ^sqlite3, zSql: cstring, nByte: i32, ppStmt: ^^sqlite3_stmt, pzTail: cstring) -> i32 ---
	sqlite3_prepare_v2 :: proc(db: ^sqlite3, zSql: cstring, nByte: i32, ppStmt: ^^sqlite3_stmt, pzTrail: ^cstring) -> i32 ---
	sqlite3_prepare_v3 :: proc(db: ^sqlite3, zSql: cstring, nByte: i32, prepFlags: u32, ppStmt: ^^sqlite3_stmt, pzTail: cstring) -> i32 ---
	sqlite3_prepare16 :: proc(db: ^sqlite3, zSql: cstring, nByte: i32, prepFlags: u32, ppStmt: ^^sqlite3_stmt, pzTail: cstring) -> i32 ---
	sqlite3_prepare16_v2 :: proc(db: ^sqlite3, zSql: cstring, nByte: i32, ppStmt: ^^sqlite3_stmt, pzTail: cstring) -> i32 ---
	sqlite3_prepare16_v3 :: proc(db: ^sqlite3, zSql: cstring, nByte: i32, prepFlags: u32, ppStmt: ^^sqlite3_stmt, pzTail: cstring) -> i32 ---

	sqlite3_step :: proc(pStmt: ^sqlite3_stmt) -> i32 ---

	sqlite3_reset :: proc(pStmt: ^sqlite3_stmt) -> i32 ---
	sqlite3_finalize :: proc(pStmt: ^sqlite3_stmt) -> i32 ---

	sqlite3_clear_bindings :: proc(pStmt: ^sqlite3_stmt) -> i32 ---

	sqlite3_sql :: proc(pStmt: ^sqlite3_stmt) -> cstring ---
	sqlite3_expanded_sql :: proc(pStmt: ^sqlite3_stmt) -> cstring ---


	sqlite3_stmt_readonly :: proc(pStmt: ^^sqlite3_stmt) -> i32 ---
	sqlite3_stmt_isexplain :: proc(pStmt: ^^sqlite3_stmt) -> i32 ---
	sqlite3_stmt_explain :: proc(pStmt: ^^sqlite3_stmt, eMode: i32) -> i32 ---
	// sqlite3_stmt_busy :: proc()


	// int sqlite3_column_count(sqlite3_stmt *pStmt);
	sqlite3_column_count :: proc(pStmt: ^sqlite3_stmt) -> i32 ---

	// 	const void *sqlite3_column_blob(sqlite3_stmt*, int iCol);
	// double sqlite3_column_double(sqlite3_stmt*, int iCol);
	// int sqlite3_column_int(sqlite3_stmt*, int iCol);
	// sqlite3_int64 sqlite3_column_int64(sqlite3_stmt*, int iCol);
	// const unsigned char *sqlite3_column_text(sqlite3_stmt*, int iCol);
	// const void *sqlite3_column_text16(sqlite3_stmt*, int iCol);
	// sqlite3_value *sqlite3_column_value(sqlite3_stmt*, int iCol);
	// int sqlite3_column_bytes(sqlite3_stmt*, int iCol);
	// int sqlite3_column_bytes16(sqlite3_stmt*, int iCol);
	// int sqlite3_column_type(sqlite3_stmt*, int iCol);
	sqlite3_column_blob :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> rawptr ---
	sqlite3_column_double :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> f64 ---
	sqlite3_column_int :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> i32 ---
	sqlite3_column_int64 :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> i64 ---
	sqlite3_column_text :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> cstring ---
	// sqlite3_column_text16 :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> cstring ---
	// sqlite3_column_value :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> sqlite3_value ---
	sqlite3_column_bytes :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> i32 ---
	sqlite3_column_bytes16 :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> i32 ---
	sqlite3_column_type :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> i32 ---
	sqlite3_column_name :: proc(stmt: ^sqlite3_stmt, iCol: i32) -> cstring ---

	sqlite3_bind_blob :: proc(stmt: ^sqlite3_stmt, idx: i32, val: rawptr, n: i32, del: Destructor) -> i32 ---
	sqlite3_bind_blob64 :: proc(stmt: ^sqlite3_stmt, idx: i32, val: rawptr, n: u64, del: Destructor) -> i32 ---
	sqlite3_bind_double :: proc(stmt: ^sqlite3_stmt, idx: i32, val: f64) -> i32 ---
	sqlite3_bind_int :: proc(stmt: ^sqlite3_stmt, idx: i32, val: i32) -> i32 ---
	sqlite3_bind_int64 :: proc(stmt: ^sqlite3_stmt, idx: i32, val: i64) -> i32 ---
	sqlite3_bind_null :: proc(stmt: ^sqlite3_stmt, idx: i32) -> i32 ---
	sqlite3_bind_text :: proc(stmt: ^sqlite3_stmt, idx: i32, val: cstring, n: i32, del: Destructor) -> i32 ---
	sqlite3_bind_text16 :: proc(stmt: ^sqlite3_stmt, idx: i32, val: rawptr, n: i32, del: Destructor) -> i32 ---
	sqlite3_bind_text64 :: proc(stmt: ^sqlite3_stmt, idx: i32, val: cstring, n: u64, del: Destructor, encoding: u8) -> i32 ---
	sqlite3_bind_value :: proc(stmt: ^sqlite3_stmt, idx: i32, val: ^sqlite3_value) -> i32 ---
	sqlite3_bind_pointer :: proc(stmt: ^sqlite3_stmt, idx: i32, ptr: rawptr, type: cstring, del: Destructor) -> i32 ---
	sqlite3_bind_zeroblob :: proc(stmt: ^sqlite3_stmt, idx: i32, n: i32) -> i32 ---
	sqlite3_bind_zeroblob64 :: proc(stmt: ^sqlite3_stmt, idx: i32, n: u64) -> i32 ---
	sqlite3_bind_parameter_count :: proc(stmt: ^sqlite3_stmt) -> i32 ---

	sqlite3_changes :: proc(db: ^sqlite3) -> i32 ---

	sqlite3_last_insert_rowid :: proc(db: ^sqlite3) -> i64 ---
}

