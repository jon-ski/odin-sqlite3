.PHONY: lib clean check
.DEFAULT_GOAL := build
SHELL := /bin/bash

CC     ?= cc
CFLAGS := -O2 -fPIC -DSQLITE_THREADSAFE=1 -DSQLITE_DEFAULT_FOREIGN_KEYS=1

SQLITE_SRC := vendor/sqlite3/sqlite3.c
SQLITE_OBJ := vendor/sqlite3/sqlite3.o
LIB        := bindings/libsqlite3.a

lib: $(LIB)

$(LIB): $(SQLITE_SRC)
	$(CC) -c $(CFLAGS) $(SQLITE_SRC) -o $(SQLITE_OBJ)
	ar rcs $(LIB) $(SQLITE_OBJ)

clean:
	rm -f $(LIB) $(SQLITE_OBJ) build/*.o

check:
	odin check . -no-entry-point
