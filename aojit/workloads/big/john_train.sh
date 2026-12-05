# John the Ripper recording workload: short self-tests and benchmarks of common formats, then cracking
# small local hash files with a wordlist, rules and incremental mode, all time-limited.
f() { echo "FAIL john: $*"; }
W=/tmp/johnwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
export HOME=$W
for fm in raw-md5 raw-sha1 raw-sha256 md5crypt sha512crypt bcrypt nt; do john --test=1 --format=$fm > /dev/null 2>&1 || f "test $fm"; done
python3 -c "
import hashlib
pw = ['password', 'letmein', 'dragon', 'sunshine1', 'qwerty', 'agent007', 'minis', 'iphone15']
open('md5.txt', 'w').write(''.join(f'u{i}:{hashlib.md5(p.encode()).hexdigest()}\n' for i, p in enumerate(pw)))
open('sha1.txt', 'w').write(''.join(f'u{i}:{hashlib.sha1(p.encode()).hexdigest()}\n' for i, p in enumerate(pw)))
open('words.txt', 'w').write('\n'.join(['password', 'letmein', 'dragon', 'sunshine', 'qwerty', 'agent', 'minis', 'iphone'] + [f'w{i}' for i in range(5000)]))"
john --format=raw-md5 --wordlist=words.txt md5.txt > /dev/null 2>&1
john --format=raw-md5 --wordlist=words.txt --rules md5.txt > /dev/null 2>&1
john --format=raw-sha1 --wordlist=words.txt --rules sha1.txt > /dev/null 2>&1
john --format=raw-md5 --incremental=Lower --max-run-time=20 md5.txt > /dev/null 2>&1
john --show --format=raw-md5 md5.txt | grep -q 'password' || f "crack md5"
john --show --format=raw-sha1 sha1.txt | grep -q 'letmein' || f "crack sha1"
cd /; rm -rf $W
echo john-train-ok
