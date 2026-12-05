# libzstd recording workload: the zstd CLI (levels, threads, long mode, dictionaries, streams,
# multiple files, test/list) on text and binary data.
f() { echo "FAIL zstd: $*"; }
W=/tmp/zstdwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
tar -C /usr/lib/python3.12 -cf src.tar json email http logging asyncio
head -c 4000000 /dev/urandom > rand.bin
for lvl in 1 3 9 15 19; do zstd -q -$lvl -c src.tar > s$lvl.zst && zstd -q -dc s$lvl.zst | cmp -s - src.tar || f "level $lvl"; done
zstd -q --fast=3 -c src.tar | zstd -q -dc | cmp -s - src.tar || f fast
zstd -q -T0 -6 -c src.tar > st.zst && zstd -q -t st.zst && zstd -l st.zst > /dev/null || f "threads/test/list"
zstd -q --long=24 -c src.tar | zstd -q -d --long=24 -c | cmp -s - src.tar || f long
zstd -q -c rand.bin | zstd -q -dc | cmp -s - rand.bin || f random
mkdir samples; i=0; for p in /usr/lib/python3.12/json/*.py /usr/lib/python3.12/email/*.py /usr/lib/python3.12/http/*.py; do cp $p samples/$i.py; i=$((i + 1)); done
zstd -q --train samples/* -o dict --maxdict=32768 || f train
for x in samples/*.py; do zstd -q -D dict -c $x | zstd -q -D dict -dc | cmp -s - $x || f "dict $x"; done
n0=$(ls samples | wc -l); zstd -q -r -9 --rm samples && [ $(ls samples/*.zst | wc -l) = $n0 ] && zstd -q -d -r --rm samples && [ $(ls samples/*.py | wc -l) = $n0 ] || f recursive
cat src.tar | zstd -q -3 --rsyncable | zstd -q -d | cmp -s - src.tar || f stream
zstd -q --adapt -c src.tar | zstd -q -dc | cmp -s - src.tar || f adapt
cd /; rm -rf $W
echo zstd-train-ok
