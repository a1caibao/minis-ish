# Start the local servers of the curl / wget workloads. Sourced; sets PIDS.
N=/tmp/aojit/net; CA=$N/ca_bundle.pem; SITE=/tmp/aojit/site
mkdir -p $SITE/docs $SITE/img
for i in $(seq 1 40); do
    { echo "<html><head><title>page $i</title><link rel=stylesheet href=style.css></head><body>"
      echo "<a href=\"p$(( (i % 40) + 1 )).html\">next</a> <a href=\"docs/d$i.txt\">doc</a> <img src=\"img/i$((i % 5)).bin\">"
      seq 1 200 | sed "s/^/<p>line $i /"; echo "</body></html>"; } > $SITE/p$i.html
    seq 1 2000 | sed "s/^/doc $i row /" > $SITE/docs/d$i.txt
done
cp $SITE/p1.html $SITE/index.html; echo 'body{color:red}' > $SITE/style.css
for i in 0 1 2 3 4; do head -c 200000 /dev/urandom > $SITE/img/i$i.bin; done
PIDS=""
start_srv() { port=$1; shift; rm -f $N/server_$port.ready; python3 "$@" & PIDS="$PIDS $!"
    n=0; while [ ! -f $N/server_$port.ready ] && [ $n -lt 600 ]; do sleep 0.1; n=$((n + 1)); done
    [ -f $N/server_$port.ready ] || echo "FAIL net: server on $port did not start"; }
stop_all() { for p in $PIDS; do kill $p 2>/dev/null; done; wait 2>/dev/null; }
