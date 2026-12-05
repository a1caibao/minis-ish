# Guest-side time limit for one workload run: sh /tmp/aojit/_limit.sh <seconds> <script>
# Run as the guest's pid 1. When the limit is reached, every other guest process is killed
# (kill -9 -1 spares pid 1), this script exits normally, and ish writes the recording made so
# far (ISH_JIT_RECORD is written when pid 1 exits): a partial image instead of nothing.
# The watchdog polls, so it is gone a few seconds after the workload ends (no stray sleep left
# for ish's halt to SIGTERM).
sh "$2" & w=$!
( t=0; while [ $t -lt "$1" ]; do sleep 5; t=$((t + 5)); kill -0 $w 2>/dev/null || exit 0; done
  echo "AOJIT-PARTIAL: guest time limit $1 s reached, recording what ran so far"; kill -9 -1 ) & d=$!
wait $w; rc=$?
wait $d 2>/dev/null
exit $rc
