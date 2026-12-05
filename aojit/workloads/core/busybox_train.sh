# busybox recording workload: busybox/busybox_train.sh of ish-arm64 (ash scripting, text utilities,
# find, archives, checksums, then grep_train.sh and find_train.sh). Its individual commands may exit
# non-zero by design (grep -c with no match, head closing pipes), so the gate is the end marker plus
# a few result checks; the translation floor catches a run that stopped early.
[ -d /usr/lib/python3.12/json ] || echo "FAIL busybox: python3 tree missing (the workload scans it)"
out=$(sh /tmp/aojit/busybox/busybox_train.sh 2>&1)
echo "$out" | tail -3
echo "$out" | grep -q '^20000100000$' || echo "$out" | grep -qE '^[0-9]+ [0-9]+$' || echo "FAIL busybox: ash arithmetic output missing"
echo "$out" | grep -q '^200000$' || echo "FAIL busybox: sort -rn n.txt missing"
echo busybox-train-ok
