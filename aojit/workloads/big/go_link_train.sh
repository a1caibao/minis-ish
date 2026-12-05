# Go linker (cmd/link) recording workload. ish's JIT code region is a fixed 120 MB that is never
# reclaimed, and compiling the standard library from an empty GOCACHE (go_train.sh) fills it with
# compile translations before the first link runs: go_link then records 0 translations. So this
# workload keeps its GOCACHE in /var/tmp/aojit-golink, which survives from the dry run to the
# recording run on the same rootfs: the dry run compiles everything, and the recording run finds
# every package in the cache and mostly runs the linker (several links with different link-only
# flags, so each one relinks without recompiling).
f() { echo "FAIL go_link: $*"; }
P=/var/tmp/aojit-golink
export GOPATH=$P/gopath GOCACHE=$P/cache GOFLAGS=-mod=mod GOPROXY=off GOTOOLCHAIN=local CGO_ENABLED=0
mkdir -p $P/app $P/cache && cd $P/app || exit 1
timeout -s KILL 300 go version || f version
cat > go.mod <<'G'
module example.com/app
go 1.23
G
cat > main.go <<'G'
package main

import (
	"encoding/json"
	"fmt"
	"os"
	"sort"
	"strings"
	"sync"
)

var build = "dev"

type Item struct {
	ID   int      `json:"id"`
	Name string   `json:"name"`
	Tags []string `json:"tags"`
}

func main() {
	var wg sync.WaitGroup
	var mu sync.Mutex
	total := 0
	for g := 0; g < 4; g++ {
		wg.Add(1)
		go func(g int) {
			defer wg.Done()
			items := make([]Item, 200)
			for i := range items {
				items[i] = Item{i, fmt.Sprintf("item-%d", i), []string{"a", "b"}}
			}
			b, _ := json.Marshal(items)
			var back []Item
			json.Unmarshal(b, &back)
			mu.Lock()
			total += len(back)
			mu.Unlock()
		}(g)
	}
	wg.Wait()
	words := strings.Fields(strings.Repeat("go build link ", 100))
	sort.Strings(words)
	fmt.Fprintln(os.Stdout, "go-app", build, total, len(words))
}
G
# the go runtime crashes now and then on this ish ("runtime: newstack at ..."), and a go build once
# hung for 25 minutes: every go command runs under a time limit, builds get up to 3 tries each
T="timeout -s KILL"
gb() { for t in 1 2 3; do $T 1200 go build "$@" > /dev/null 2>&1 && return 0; echo "WARN go_link: build try $t ($*)"; done; return 1; }
gb -o app0 . && $T 120 ./app0 | grep -q 'go-app dev 800' || f "build/run"
n=0
for i in 1 2 3 4; do
    rm -f app$i
    gb -ldflags="-X main.build=b$i" -o app$i . && n=$((n + 1))
done
gb -ldflags='-s -w -X main.build=rel' -o apprel . && n=$((n + 1))
[ $n -ge 3 ] || f "only $n of 5 links"
[ -x app1 ] && $T 120 ./app1 | grep -q 'go-app b1' || echo "WARN go_link: app1 did not run"
$T 300 go tool nm app0 > /dev/null 2>&1 || echo "WARN go_link: nm"
rm -f app0 app1 app2 app3 app4 apprel
echo go-link-train-ok
