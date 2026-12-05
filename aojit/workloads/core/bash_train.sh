# bash recording workload: core/bash_script.sh (scripting) and interactive bash under a pty.
bash /tmp/aojit/core/bash_script.sh > /tmp/bash.out 2>&1 || { echo "FAIL bash: script exit $?"; tail -5 /tmp/bash.out; }
grep -q 'bash script done' /tmp/bash.out || echo "FAIL bash: script did not finish"
bash -c 'source /tmp/aojit/core/bash_script.sh' > /dev/null 2>&1 || echo "FAIL bash: sourced script"
python3 /tmp/aojit/core/pty_drive.py bash || echo "FAIL bash: interactive"
echo bash-train-ok
