# libstdc++ / libgcc_s recording workload: the C++ agent program (built by cxx_setup.sh) and node,
# which links both libraries.
cd /tmp/aojit/core/cxx
for i in 1 2; do ./agent 2 > /tmp/cxx.out || { echo "FAIL cxx: agent exit $?"; break; }; done
grep -q 'cxx checksum' /tmp/cxx.out || echo "FAIL cxx: no checksum"
node -e '
const m = new Map(); for (let i = 0; i < 200000; i++) m.set("k" + i, i);
let s = 0; for (const [k, v] of m) s += v;
const re = /k(\d+)7$/; let h = 0; for (const k of m.keys()) if (re.test(k)) h++;
try { JSON.parse("{bad"); } catch (e) { h++; }
const buf = Buffer.alloc(1 << 20, 7); require("zlib").gunzipSync(require("zlib").gzipSync(buf));
console.log(s, h, Intl.NumberFormat("en-US").format(s), new Date(0).toISOString());
' > /dev/null || echo "FAIL cxx: node"
echo cxx-train-ok
