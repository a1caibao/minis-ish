# Go toolchain recording workload (go, compile, link): build a few modules offline (stdlib only):
# net/http server+client, encoding/json, regexp, goroutines, tests, vet, a cgo-free static build.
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
	"io"
	"net/http"
	"net/http/httptest"
	"regexp"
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
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		items := make([]Item, 500)
		for i := range items {
			items[i] = Item{i, fmt.Sprintf("item-%d", i), []string{"a", "b"}}
		}
		json.NewEncoder(w).Encode(items)
	}))
	defer srv.Close()
	var wg sync.WaitGroup
	var mu sync.Mutex
	total := 0
	for g := 0; g < 8; g++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			resp, err := http.Get(srv.URL)
			if err != nil {
				panic(err)
			}
			b, _ := io.ReadAll(resp.Body)
			var items []Item
			json.Unmarshal(b, &items)
			mu.Lock()
			total += len(items)
			mu.Unlock()
		}()
	}
	wg.Wait()
	re := regexp.MustCompile(`item-(\d+)7$`)
	words := strings.Fields(strings.Repeat("go build test vet fmt ", 2000))
	sort.Strings(words)
	n := 0
	for i := 0; i < 5000; i++ {
		if re.MatchString(fmt.Sprintf("item-%d", i)) {
			n++
		}
	}
	fmt.Println("go-app", total, n, len(words))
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
go build -o app . && ./app | grep -q 'go-app 4000' || f "build/run"
go vet ./... || f vet
go test -count=1 ./... > /dev/null || f test
gofmt -l . > /dev/null || f gofmt
go build -ldflags='-s -w' -trimpath -o app2 . || f "release build"
GOOS=darwin GOARCH=arm64 go build -o app-darwin . || f "cross build"
rm -rf $GOCACHE && go build -a -o app3 . || f "rebuild std"
cd /; rm -rf $W
echo go-train-ok
