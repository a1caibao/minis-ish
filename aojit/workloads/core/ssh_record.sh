# ssh / scp recording workload: sshd (openssh-server) on 127.0.0.1:2222 in the background of the
# same ish, then ssh/ssh_train.sh of ish-arm64 (fresh handshakes across host key / user key / KEX /
# cipher choices, streams, stdin, scp both ways). Only the client binaries are recorded.
[ -f /tmp/aojit/ssh/blob1m ] || head -c 1048576 /dev/urandom > /tmp/aojit/ssh/blob1m
/usr/sbin/sshd -D -e -p 2222 -o ListenAddress=127.0.0.1 -o PermitRootLogin=prohibit-password -o UseDNS=no \
    -o "Subsystem=sftp /usr/lib/ssh/sftp-server" 2> /tmp/sshd.log & spid=$!
C="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -o ConnectTimeout=10 -o LogLevel=ERROR"
n=0; while ! ssh -p 2222 $C root@127.0.0.1 true 2>/dev/null && [ $n -lt 60 ]; do sleep 1; n=$((n + 1)); done
[ $n -lt 60 ] || { echo "FAIL ssh: sshd did not start"; tail -5 /tmp/sshd.log; }
AOJIT_SSH=127.0.0.1:2222 sh /tmp/aojit/ssh/ssh_train.sh
kill $spid 2>/dev/null; wait $spid 2>/dev/null
