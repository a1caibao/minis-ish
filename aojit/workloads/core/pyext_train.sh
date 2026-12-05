# python lib-dynload recording workload: pyext/pyext_train.sh of ish-arm64 with the local TLS server
# (host-made certificates, so the _ssl/_socket/select paths run), checked.
[ -s /tmp/aojit/net/rsa.crt ] || echo "FAIL pyext: no certificates"
sh /tmp/aojit/pyext/pyext_train.sh > /tmp/pyext.out 2>&1 || echo "FAIL pyext: exit $?"
grep -q '⚠️' /tmp/pyext.out && { echo "FAIL pyext: TLS part skipped"; cat /tmp/pyext.out; }
grep -qi 'Traceback' /tmp/pyext.out && { echo "FAIL pyext: python error"; tail -5 /tmp/pyext.out; }
grep -q pyext-train-ok /tmp/pyext.out || echo "FAIL pyext: script did not finish"
echo pyext-train-ok
