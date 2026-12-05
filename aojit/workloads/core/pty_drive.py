"""Drive interactive programs through a pseudo-terminal (readline, ncurses, interactive bash).
usage: python3 pty_drive.py <session> [...]   sessions: bash python bc sqlite less curses tput all
Prints 'FAIL term: ...' and exits 1 when a program does not answer."""
import fcntl, os, pty, re, select, signal, struct, sys, termios, time

ENV = dict(os.environ, TERM='xterm-256color', HOME='/root', LANG='C.UTF-8', PS1='PROMPT$ ', INPUTRC='/dev/null')


PROCS = []


def reap():
    # Kill every program still attached to a pty: a leftover child would keep the ish run alive.
    for p in PROCS:
        try:
            os.kill(p.pid, signal.SIGKILL)
            os.waitpid(p.pid, 0)
        except (ProcessLookupError, ChildProcessError):
            pass
        try:
            os.close(p.fd)
        except OSError:
            pass
    PROCS.clear()


def fail(msg):
    print(f'FAIL term: {msg}', flush=True)
    reap()
    os._exit(1)


class P:
    def __init__(self, argv, rows=40, cols=120):
        self.argv = argv
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            try:
                os.execvpe(argv[0], argv, ENV)
            finally:
                os._exit(127)
        fcntl.ioctl(self.fd, termios.TIOCSWINSZ, struct.pack('HHHH', rows, cols, 0, 0))
        self.buf = b''
        PROCS.append(self)

    def _read(self, t):
        r, _, _ = select.select([self.fd], [], [], t)
        if not r:
            return None
        try:
            d = os.read(self.fd, 65536)
        except OSError:
            d = b''
        return d

    def expect(self, pat, t=180):
        rx = re.compile(pat.encode() if isinstance(pat, str) else pat)
        end = time.time() + t
        while True:
            m = rx.search(self.buf)
            if m:
                self.buf = self.buf[m.end():]
                return m
            left = end - time.time()
            if left <= 0:
                fail(f'{self.argv[0]}: timeout waiting for {pat!r}; tail {self.buf[-300:]!r}')
            d = self._read(left)
            if d == b'':
                fail(f'{self.argv[0]}: EOF waiting for {pat!r}; tail {self.buf[-300:]!r}')
            if d:
                self.buf += d

    def settle(self, quiet=0.4, t=60):
        end = time.time() + t
        while time.time() < end:
            d = self._read(quiet)
            if d is None:
                return
            if d == b'':
                return
            self.buf += d
        self.buf = self.buf[-100000:]

    def send(self, s, slow=False):
        b = s.encode() if isinstance(s, str) else s
        if slow:
            for i in range(len(b)):
                os.write(self.fd, b[i:i + 1])
        else:
            os.write(self.fd, b)

    def wait(self, t=120):
        end = time.time() + t
        while time.time() < end:
            pid, st = os.waitpid(self.pid, os.WNOHANG)
            if pid:
                return os.waitstatus_to_exitcode(st)
            d = self._read(0.2)
            if d:
                self.buf = (self.buf + d)[-100000:]
        os.kill(self.pid, signal.SIGKILL)
        fail(f'{self.argv[0]}: did not exit')


UP, DOWN, LEFT, RIGHT, HOME, END = '\x1b[A', '\x1b[B', '\x1b[D', '\x1b[C', '\x01', '\x05'


def bash():
    p = P(['bash', '--noprofile', '--norc', '-i'])
    pr = r'PROMPT\$ '
    p.expect(pr)
    for rnd in range(3):
        p.send('echo hello wrold\n', slow=True); p.expect('hello wrold'); p.expect(pr)
        p.send(UP + '\x7f\x7f\x7f\x7f\x7fworld' + HOME + '\x1bf\x1bf' + END + ' again\n'); p.expect('world again'); p.expect(pr)
        p.send('ech\t "tab done"\n'); p.expect('tab done'); p.expect(pr)
        p.send('ls /usr/li\t\n'); p.expect(pr)
        p.send('ls /etc/pass\t\t\n'); p.expect(pr)
        p.send('cd /usr/lib/pyth\t; pwd\n'); p.expect('/usr/lib/python3'); p.expect(pr)
        p.send('for i in 1 2 3; do echo n$i; done\n'); p.expect('n3'); p.expect(pr)
        p.send('\x12hello\x1b\n'); p.settle(); p.send('\n'); p.expect(pr)
        p.send('x="' + 'abcdefghij' * 25 + '"; echo ${#x}\n'); p.expect('250'); p.expect(pr)
        p.send('echo one two three\x17\x17four\n'); p.expect('one four'); p.expect(pr)
        p.send('echo abc' + LEFT * 2 + 'X' + RIGHT * 2 + 'Y\n'); p.expect('aXbcY'); p.expect(pr)
        p.send('history | tail -3; fc -l -2\n'); p.expect(pr)
        p.send('!!\n'); p.expect(pr)
        p.send('set -o vi\n'); p.expect(pr)
        p.send('echo vimode\x1b0wcwVIMODE\x1b\n'); p.expect('VIMODE'); p.expect(pr)
        p.send('set -o emacs; bind -p | head -3; complete -p | head -2\n'); p.expect(pr)
        p.send('sleep 30\n'); p.settle(1); p.send('\x03'); p.expect(pr)
        p.send('\x0c'); p.settle()
        p.send('cd /; echo $((6*7))\n'); p.expect('42'); p.expect(pr)
    p.send('exit\n'); p.wait()


def python():
    p = P(['python3', '-i', '-q'])
    pr = r'>>> '
    p.expect(pr)
    for rnd in range(2):
        p.send('import o\t\t'); p.settle(); p.send('s, json\n'); p.expect(pr)
        p.send('os.pa\t\t'); p.settle(); p.send('th.join("a", "b")\n'); p.expect("'a/b'"); p.expect(pr)
        p.send('def f(x):\n    return x * 2\n\n'); p.expect(pr)
        p.send('[f(i) for i in range(5)]\n'); p.expect(r'\[0, 2, 4, 6, 8\]'); p.expect(pr)
        p.send(UP + UP + '\n'); p.settle(); p.send('\n'); p.expect(pr)
        p.send('json.dumps({"a": 1})' + LEFT * 3 + '2' + END + '\n'); p.expect(pr)
        p.send('"x" * 300\n'); p.expect(pr)
        p.send('\x12def\x1b\n'); p.settle(); p.send('\n\n'); p.expect(pr)
    p.send('exit()\n'); p.wait()


def bc():
    p = P(['bc', '-l'])
    p.settle(1)
    for i in range(20):
        p.send(f'scale=30; s({i}) + e(1) * {i}\n'); p.expect(r'\d\r?\n')
    p.send('define f(n) { if (n < 2) return n; return f(n-1) + f(n-2); }\nf(18)\n'); p.expect('2584')
    p.send(UP + '\n'); p.expect('2584')
    p.send('quit\n'); p.wait()


def sqlite():
    p = P(['sqlite3', '/tmp/term.db'])
    pr = r'sqlite> '
    p.expect(pr)
    p.send('create table if not exists t(id integer primary key, name text);\n'); p.expect(pr)
    for i in range(30):
        p.send(f"insert into t(name) values('row {i}');\n"); p.expect(pr)
    p.send('select count(*) from t;\n'); p.expect(pr)
    p.send(UP + '\n'); p.expect(pr)
    p.send('.tables\n'); p.expect(pr)
    p.send('.schema t\n'); p.expect(pr)
    p.send('.mode box\nselect * from t limit 5;\n'); p.expect(pr)
    p.send('.quit\n'); p.wait()
    os.unlink('/tmp/term.db')


def less():
    for f in ('/usr/lib/python3.12/os.py', '/etc/services'):
        p = P(['less', '-R', f])
        p.settle(1)
        for k in [' ', ' ', 'b', '/def \n', 'n', 'n', 'N', 'G', 'g', '50%', '-N', ' ', '-N', '?import\n', 'j' * 30, 'k' * 10, 'F']:
            p.send(k); p.settle(0.3)
        p.send('\x03'); p.settle(0.3); p.send('q'); p.wait()
    p = P(['sh', '-c', 'seq 1 20000 | less'])
    p.settle(1)
    for k in [' ' * 20, 'G', '/1999\n', 'q']:
        p.send(k); p.settle(0.3)
    p.wait()


def curses():
    p = P(['python3', '/tmp/aojit/core/curses_app.py'])
    p.expect('READY')
    for k in 'jjjjkkhhllx' * 5 + '\t\t+++---':
        p.send(k); p.settle(0.05, 5)
    for k in ['\x1b[A', '\x1b[B', '\x1b[5~', '\x1b[6~', '\x1bOP', 'p' * 20]:
        p.send(k); p.settle(0.1, 5)
    p.send('q'); p.expect('CURSES-DONE'); p.wait()


def tput():
    import subprocess
    for t in ('xterm-256color', 'vt100', 'linux', 'screen'):
        e = dict(ENV, TERM=t)
        for args in (['tput', 'cols'], ['tput', 'lines'], ['tput', 'colors'], ['tput', 'setaf', '1'], ['tput', 'cup', '5', '10'],
                     ['tput', 'clear'], ['tput', 'bold'], ['tput', 'sgr0'], ['infocmp'], ['infocmp', '-1', '-x'], ['clear'],
                     ['toe', '-a']):
            r = subprocess.run(args, env=e, capture_output=True)
            if r.returncode not in (0, 1):
                fail(f'{" ".join(args)} TERM={t}: exit {r.returncode}')
    r = subprocess.run(['tic', '-o', '/tmp/ti', '-x', '-'], input=subprocess.run(['infocmp', '-x', 'xterm-256color'],
                       capture_output=True, env=ENV).stdout, capture_output=True)
    if r.returncode:
        fail(f'tic: {r.stderr[-200:]!r}')


S = {'bash': bash, 'python': python, 'bc': bc, 'sqlite': sqlite, 'less': less, 'curses': curses, 'tput': tput}
signal.signal(signal.SIGALRM, lambda *a: fail('session watchdog (600 s)'))
for name in (S if sys.argv[1:] == ['all'] else sys.argv[1:]):
    t = time.time()
    signal.alarm(600)
    try:
        S[name]()
    finally:
        signal.alarm(0)
        reap()
    print(f'term session {name} ok ({time.time() - t:.1f}s)', flush=True)
