# libffi recording workload: python ctypes (calls, varargs, structs by value, callbacks/closures)
# and cffi ABI mode, the two ways agents' python reaches libffi.
python3 - <<'PY' || echo "FAIL libffi: ctypes"
import ctypes, struct
libc = ctypes.CDLL(None)
libc.strlen.restype = ctypes.c_size_t
for i in range(20000): libc.strlen(b'hello world %d' % i)
buf = ctypes.create_string_buffer(128)
for i in range(5000): libc.snprintf(buf, 128, b'%d %s %.3f %c', ctypes.c_int(i), b'str', ctypes.c_double(i / 7), ctypes.c_int(65))
assert buf.value.startswith(b'4999 str')
class Div(ctypes.Structure): _fields_ = [('quot', ctypes.c_int), ('rem', ctypes.c_int)]
libc.div.restype = Div; libc.div.argtypes = [ctypes.c_int, ctypes.c_int]
for i in range(1, 5000): r = libc.div(1000003, i); assert r.quot * i + r.rem == 1000003
CMP = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int))
cmp = CMP(lambda a, b: a[0] - b[0])
for n in (10, 1000, 20000):
    arr = (ctypes.c_int * n)(*[(i * 7919) % n for i in range(n)])
    libc.qsort(arr, n, ctypes.sizeof(ctypes.c_int), cmp)
    assert list(arr[:5]) == sorted(arr)[:5]
libc.pow.restype = ctypes.c_double; libc.pow.argtypes = [ctypes.c_double, ctypes.c_double]
s = sum(libc.pow(1.0001, i) for i in range(20000))
class P(ctypes.Structure): _fields_ = [('x', ctypes.c_double), ('y', ctypes.c_double), ('t', ctypes.c_char * 8)]
CB = ctypes.CFUNCTYPE(ctypes.c_double, P, ctypes.c_int)
f = CB(lambda p, k: p.x * k + p.y)
for i in range(5000): f(P(1.5, i, b'tag'), 3)
print('ctypes ok')
PY
python3 - <<'PY' || echo "FAIL libffi: cffi"
import cffi
ffi = cffi.FFI()
ffi.cdef("""
size_t strlen(const char *); int abs(int); double sqrt(double); int snprintf(char *, size_t, const char *, ...);
void qsort(void *, size_t, size_t, int (*)(const void *, const void *));
typedef struct { int quot; int rem; } div_t; div_t div(int, int);
""")
lib = ffi.dlopen(None)
for i in range(20000): lib.strlen(b'abc'); lib.abs(-i); lib.sqrt(float(i))
buf = ffi.new('char[64]')
for i in range(3000): lib.snprintf(buf, 64, b'%d-%s', ffi.cast('int', i), ffi.new('char[]', b'x'))
@ffi.callback('int(const void *, const void *)')
def cmp(a, b): return ffi.cast('int *', a)[0] - ffi.cast('int *', b)[0]
arr = ffi.new('int[]', [(i * 31) % 5000 for i in range(5000)])
lib.qsort(arr, 5000, ffi.sizeof('int'), cmp)
assert arr[0] == 0 and arr[4999] == 4999
for i in range(1, 3000): r = lib.div(99991, i); assert r.quot * i + r.rem == 99991
print('cffi ok')
PY
echo ffi-train-ok
