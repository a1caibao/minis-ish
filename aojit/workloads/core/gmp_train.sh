# GMP recording workload: the GMP program (built by cxx_setup.sh) and gcc, whose constant folding
# and mpfr/mpc paths call into libgmp.
cd /tmp/aojit/core/cxx
for i in 1 2 3; do ./gmpwl > /tmp/gmp.out || echo "FAIL gmp: exit $?"; done
grep -q 'primes=40' /tmp/gmp.out || echo "FAIL gmp: wrong output"
cat > /tmp/fold.c <<'C'
#include <math.h>
double t[] = { 1e308 * 10.0 / 3.0, 0.1 + 0.2, 1.0 / 3.0 * 3.0, 2.5e-300 * 1e-10 };
long double l = 3.14159265358979323846264338327950288L * 2.0L;
double f(void) { return sin(1.0) + cos(2.0) + exp(3.5) + log(10.0) + pow(2.0, 0.5) + atan2(1.0, 3.0) + cbrt(27.0); }
unsigned long long big = 18446744073709551615ULL / 3ULL * 2ULL;
_Complex double z = (1.0 + 2.0i) * (3.0 - 1.0i);
C
gcc -O2 -c /tmp/fold.c -o /tmp/fold.o || echo "FAIL gmp: gcc"
echo gmp-train-ok
