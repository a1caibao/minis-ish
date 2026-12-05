# node recording workload: node/node_train.sh of ish-arm64 (tasks, npm CLI, fetch; cf / MCP parts are
# skipped when not installed), checked. npm i and fetch need the network (GitHub runners have it).
sh /tmp/aojit/node/node_train.sh > /tmp/node.out 2>&1 || echo "FAIL node: exit $?"
grep -E 'Error|ERR!' /tmp/node.out | grep -v 'cf not installed\|MCP servers not installed' | head -5 | sed 's/^/FAIL node: /'
[ -d /tmp/trainnp/node_modules/ms ] || echo "FAIL node: npm install"
echo node-train-ok
