#!/bin/bash
# bash scripting paths agents' scripts take: arrays, associative arrays, [[ ]], =~, parameter expansion,
# functions, subshells, process substitution (when the kernel has /dev/fd), here-docs, read loops, printf, traps, set -euo pipefail.
set -euo pipefail
shopt -s extglob nullglob
declare -A count=()
declare -a list=()
fib() { local a=0 b=1 i; for ((i = 0; i < $1; i++)); do ((b = a + b, a = b - a)); done; echo $a; }
for ((i = 0; i < 30000; i++)); do
    s="item-$i-${RANDOM}"
    [[ $s =~ ^item-([0-9]+)-([0-9]+)$ ]] && n=${BASH_REMATCH[1]}
    case $((n % 5)) in 0) count[zero]=$(( ${count[zero]:-0} + 1 )) ;; 1|2) count[low]=$(( ${count[low]:-0} + 1 )) ;; *) count[high]=$(( ${count[high]:-0} + 1 )) ;; esac
    ((i % 100 == 0)) && list+=("${s^^}")
done
echo "fib $(fib 90) count ${count[zero]} ${count[low]} ${count[high]} list ${#list[@]}"
str="The quick brown fox jumps over the lazy dog"
for ((i = 0; i < 3000; i++)); do
    a=${str// /_}; b=${str,,}; c=${str:4:5}; d=${str/#The/A}; e=${str%% *}; f=${str##* }; g=${#str}
    h=${str//+([aeiou])/}; arr=($str); j=${arr[@]:2:3}
done
echo "$a|$c|$d|$e|$f|$g|$h|$j"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
for i in {1..200}; do printf '%05d,%s,%d\n' "$i" "user$((i % 17))" $((i * 37 % 1000)); done > "$tmp/data.csv"
declare -A total=()
while IFS=, read -r id user score; do total[$user]=$(( ${total[$user]:-0} + 10#$score )); done < "$tmp/data.csv"
for k in "${!total[@]}"; do echo "$k ${total[$k]}"; done | sort -k2 -n | tail -2
# Process substitution <(...) needs /dev/fd/N to reopen a pipe. ish has no /dev/fd and its /proc/self/fd/N
# links are plain symlinks (a pipe reads "unknown:[ino]"), so opening /dev/fd/63 fails with ENOENT and,
# under set -e, ended this script at the mapfile below. Probe it in a subshell; without it take the same
# paths (mapfile, diff, here-strings) through temp files and a here-string instead.
if ( read -r probe < <(echo y) && [[ $probe == y ]] ) 2> /dev/null; then
    mapfile -t lines < <(grep -E 'user1[0-6]' "$tmp/data.csv")
    diff <(sort "$tmp/data.csv") <(sort -r "$tmp/data.csv" | sort) > /dev/null && echo "procsub ok"
else
    mapfile -t lines <<< "$(grep -E 'user1[0-6]' "$tmp/data.csv")"
    sort "$tmp/data.csv" > "$tmp/a"; sort -r "$tmp/data.csv" | sort > "$tmp/b"
    diff "$tmp/a" "$tmp/b" > /dev/null && echo "procsub unavailable (no /dev/fd), temp files ok"
fi
echo "mapfile ${#lines[@]}"
cat <<-HEREDOC > "$tmp/h.txt"
	user: ${USER:-root}
	date: $(date +%Y)
	sum: $(( 6 * 7 ))
	HEREDOC
grep -q 'sum: 42' "$tmp/h.txt"
out=$( (cd /usr/lib && for f in *.so*; do echo "$f"; done) | wc -l ); echo "subshell $out"
coproc CAT { cat; }; echo ping >&"${CAT[1]}"; read -r reply <&"${CAT[0]}"; exec {CAT[1]}>&-; wait || true
[[ $reply == ping ]] || { echo "FAIL bash: coproc"; exit 1; }
f() { local -n ref=$1; ref=(x y z); }; f out_arr; [[ ${#out_arr[@]} -eq 3 ]]
printf -v padded '%-10s|%5.2f|%x' name 3.14159 255; echo "$padded"
set +e; (exit 3); rc=$?; set -e; [[ $rc -eq 3 ]]
for i in $(seq 1 40); do bash -c 'echo $(( $1 * 2 ))' _ "$i" > /dev/null; done
echo "bash script done"
