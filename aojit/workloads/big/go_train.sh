# Go toolchain recording workload (go, compile, link), light: build one small module offline
# (stdlib only: encoding/json, strings, sort, sync and their dependencies; no net/http, no cross or
# -a rebuild of the standard library), run it, go test, gofmt and a stripped release link.
f() { echo "FAIL go: $*"; }
export GOPATH=/tmp/gowl/gopath GOCACHE=/tmp/gowl/cache GOFLAGS=-mod=mod GOPROXY=off GOTOOLCHAIN=local CGO_ENABLED=0
W=/tmp/gowl; rm -rf $W; mkdir -p $W/app $W/lib && cd $W/app || exit 1
go version || f version
cat > go.mod <<'G'
module example.com/app
go 1.23
G
cat > main.go <<'G'
package main

import (
	"encoding/json"
	"fmt"
	"sort"
	"strings"
	"sync"
)

type Item struct {
	ID   int      `json:"id"`
	Name string   `json:"name"`
	Tags []string `json:"tags"`
}

func main() {
	var wg sync.WaitGroup
	var mu sync.Mutex
	total := 0
	for g := 0; g < 8; g++ {
		wg.Add(1)
		go func(g int) {
			defer wg.Done()
			items := make([]Item, 500)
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
	words := strings.Fields(strings.Repeat("go build test vet fmt ", 2000))
	sort.Strings(words)
	fmt.Println("go-app", total, len(words))
}
G
cat > main_test.go <<'G'
package main

import "testing"

func TestSum(t *testing.T) {
	s := 0
	for i := 0; i < 100; i++ {
		s += i
	}
	if s != 4950 {
		t.Fatal(s)
	}
}
func BenchmarkSprintf(b *testing.B) {
	for i := 0; i < b.N; i++ {
		_ = i * 2
	}
}
G
# the go runtime crashes now and then on this ish ("runtime: newstack at ..."): up to 3 tries
ok=0; for t in 1 2 3; do go build -o app . > /dev/null 2>&1 && ./app | grep -q 'go-app 4000' && { ok=1; break; }; echo "WARN go: build/run try $t"; done
[ $ok = 1 ] || f "build/run"
gofmt -l . > /dev/null || f gofmt
# go test and the stripped link crash the go runtime on this ish ("runtime: newstack at ..."); run, unchecked
go test -count=1 ./... > /dev/null 2>&1 || echo "WARN go: test (unchecked)"
go build -ldflags='-s -w' -trimpath -o app2 . > /dev/null 2>&1 || echo "WARN go: release build (unchecked)"
cd /; rm -rf $W
echo go-train-ok
