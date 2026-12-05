# libpython recording workload: every task of py/tasks once (ish-arm64 python_train.sh), checked.
for t in /tmp/aojit/py/tasks/*.sh; do sh $t > /dev/null 2>/tmp/pytask.err || { echo "FAIL python: $t"; tail -3 /tmp/pytask.err; }; done
echo python-train-ok
