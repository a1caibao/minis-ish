# Guest-side time limit for one workload run: sh /tmp/aojit/_limit.sh <seconds> <script>
# Run as the guest's pid 1. When the limit is reached, every other guest process is killed
# (kill -9 -1 spares pid 1), this script exits normally, and ish writes the recording made so
# far (ISH_JIT_RECORD is written when pid 1 exits): a partial image instead of nothing.
sh "$2" & w=$!
( sleep "$1"; echo "AOJIT-PARTIAL: guest time limit $1 s reached, recording what ran so far"; kill -9 -1 ) & d=$!
wait $w; rc=$?
kill $d 2>/dev/null
exit $rc
