# jq (libjq) recording workload: the filters agents run on API output: paths, select/map, group_by,
# sort_by, reduce, string ops, regex (test/capture/sub via oniguruma), @csv/@tsv/@base64, --arg, -s, -r, -c.
f() { echo "FAIL jq: $*"; }
W=/tmp/jqwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
python3 -c "
import json, random; random.seed(2)
items = [{'id': i, 'name': f'repo-{i}', 'owner': {'login': f'u{i % 50}', 'type': 'User' if i % 3 else 'Org'},
          'stars': random.randint(0, 5000), 'topics': random.sample(['ai', 'ios', 'cli', 'web', 'rust', 'go'], 2),
          'created_at': f'2024-{1 + i % 12:02d}-{1 + i % 28:02d}T10:00:00Z', 'desc': None if i % 7 == 0 else f'Repo number {i}'} for i in range(20000)]
json.dump({'total': len(items), 'items': items}, open('api.json', 'w'))
for i in range(200): print(json.dumps({'ts': i, 'level': 'error' if i % 9 == 0 else 'info', 'msg': f'event {i}'}))" > events.ndjson || f gen
for i in 1 2 3; do jq '.items | length' api.json > /dev/null || f length; done
jq -r '.items[] | select(.stars > 4000) | .name' api.json > /dev/null || f select
jq '[.items[] | {n: .name, s: .stars}] | sort_by(-.s) | .[:10]' api.json > /dev/null || f sort_by
jq 'reduce .items[] as $i ({}; .[$i.owner.login] += $i.stars)' api.json > /dev/null || f reduce
jq '.items | group_by(.owner.type) | map({type: .[0].owner.type, n: length, avg: (map(.stars) | add / length)})' api.json > /dev/null || f group_by
jq -r '.items[] | select(.desc != null and (.desc | test("number 1[0-9]{2}$"))) | .desc | ascii_upcase' api.json > /dev/null || f regex
jq -r '.items[:500][] | (.desc // "") | capture("(?<word>[a-z]+) (?<num>\\d+)")? | .num' api.json > /dev/null || f capture
jq -r '.items[:2000][] | [.id, .name, .stars, (.topics | join(";"))] | @csv' api.json > /dev/null || f csv
jq -r '.items[:2000][] | [.id, .owner.login] | @tsv' api.json > /dev/null || f tsv
jq -r '.items[:500][] | .name | @base64 | @base64d' api.json > /dev/null || f base64
jq --arg o u7 --argjson m 100 '[.items[] | select(.owner.login == $o and .stars > $m)] | length' api.json > /dev/null || f arg
jq -c 'select(.level == "error")' events.ndjson | wc -l | grep -q 23 || f ndjson
jq -s 'map(.ts) | add' events.ndjson > /dev/null || f slurp
jq '.items[0] | paths | map(tostring) | join(".")' api.json > /dev/null || f paths
jq '.items[:1000] | map(.created_at | fromdateiso8601 | strftime("%Y-%m")) | unique' api.json > /dev/null || f dates
jq '.items[:3000] | map(.topics) | flatten | reduce .[] as $t ({}; .[$t] += 1) | to_entries | sort_by(.value)' api.json > /dev/null || f to_entries
jq '.items[0] |= . + {extra: true} | .items[0] | del(.desc) | keys' api.json > /dev/null || f update
jq -n '[range(0; 100000)] | map(. * 2) | add' > /dev/null || f range
jq -n 'def fib: if . < 2 then . else (. - 1 | fib) + (. - 2 | fib) end; 20 | fib' > /dev/null || f def
echo '{"a": [1, {"b": null}]}' | jq -e '.a[1].b' > /dev/null; [ $? = 1 ] || f "-e exit status"
echo 'not json' | jq . 2>/dev/null && f "bad json accepted"
cd /; rm -rf $W
echo jq-train-ok
