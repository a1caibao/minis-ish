# Client keys and the local sshd config of the ssh/scp recording (ssh/keys.sh of ish-arm64).
set -e
sh /tmp/aojit/ssh/keys.sh > /tmp/aojit/ssh/client_keys.pub
ssh-keygen -A > /dev/null
mkdir -p /root/.ssh && cat /tmp/aojit/ssh/client_keys.pub >> /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys
echo ssh-setup-ok
