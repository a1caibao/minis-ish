# musl recording workload: shell/musl_train.sh of ish-arm64 (pip, matplotlib, python stdlib, node,
# the busybox pipeline, bzip2, self-modifying code, busybox grep/find), with every step checked.
f() { echo "FAIL musl: $*"; }
python3 -m pip list > /dev/null || f "pip list"
python3 /tmp/aojit/charts/mpl_chart.py > /dev/null || f "mpl_chart"
python3 -c "
import hashlib,json,zlib,re,sqlite3
d=json.dumps(list(range(300000))).encode()
print(hashlib.sha256(zlib.decompress(zlib.compress(d))).hexdigest()[:16], sum(len(m.group()) for m in re.finditer(r'\d+', d.decode())))
c=sqlite3.connect(':memory:'); c.execute('create table t(x)'); c.executemany('insert into t values(?)',[(i,) for i in range(50000)]); print(c.execute('select sum(x) from t').fetchone())" > /dev/null || f "python stdlib"
node /tmp/aojit/shell/node.js > /dev/null || f "node"
sh /tmp/aojit/shell/shell_out.sh > /dev/null || f "shell_out"
n=$(bzip2 -c /tmp/aojit/shell/bz.in | bzip2 -dc | wc -c); [ "$n" -gt 1000000 ] || f "bzip2 ($n bytes)"
python3 /tmp/aojit/shell/selfmod.py > /dev/null || f "selfmod"
sh /tmp/aojit/busybox/grep_train.sh || f "grep_train"
sh /tmp/aojit/busybox/find_train.sh || f "find_train"
echo musl-train-ok
