# node recording workload (light): node start-up, small JSON / fs / text scripts, the npm CLI
# (version, config, ls) and one small npm install (the network is there on GitHub runners).
cd /tmp/aojit/node || { echo "FAIL node: no workloads"; exit 1; }
for i in 1 2 3; do node -e 'console.log(JSON.stringify({ok: true, n: process.argv.length}))' > /dev/null || echo "FAIL node: start"; done
for t in json_task fs_task text_task; do node $t.js > /tmp/node.$t.out 2>&1 || { echo "FAIL node: $t"; tail -3 /tmp/node.$t.out; }; done
echo "require('/usr/lib/node_modules/npm/lib/cli.js')(process)" > /tmp/npmcli.js
node /tmp/npmcli.js --version > /dev/null || echo "FAIL node: npm --version"
node /tmp/npmcli.js config get registry > /dev/null; node /tmp/npmcli.js ls -g --depth=0 > /dev/null
rm -rf /tmp/trainnp; node /tmp/npmcli.js i --prefix /tmp/trainnp ms --no-audit --no-fund > /tmp/npm.out 2>&1
[ -d /tmp/trainnp/node_modules/ms ] || { echo "FAIL node: npm install"; tail -3 /tmp/npm.out; }
echo node-train-ok
