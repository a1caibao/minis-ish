# readline / ncurses recording workload: interactive bash, the python REPL, bc and the sqlite3 shell
# (readline line editing, history, completion, search), less, a curses app and the ncurses tools,
# all through a pseudo-terminal (core/pty_drive.py).
python3 /tmp/aojit/core/pty_drive.py all || echo "FAIL term: pty_drive exit $?"
echo term-train-ok
