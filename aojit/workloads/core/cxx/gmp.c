/* GMP workload: big factorials, Fibonacci, powm (RSA-like), primality, gcd/lcm, sqrt, string I/O. */
#include <gmp.h>
#include <stdio.h>
#include <string.h>
int main(void) {
    mpz_t a, b, c, m, e; mpz_inits(a, b, c, m, e, NULL);
    mpz_fac_ui(a, 20000); size_t digits = mpz_sizeinbase(a, 10);
    mpz_fib_ui(b, 100000);
    mpz_gcd(c, a, b); mpz_lcm(c, c, b);
    char *s = mpz_get_str(NULL, 10, b); mpz_set_str(c, s, 10); if (mpz_cmp(b, c)) return 1;
    gmp_randstate_t st; gmp_randinit_default(st); gmp_randseed_ui(st, 7);
    int primes = 0;
    for (int i = 0; i < 40; i++) { mpz_urandomb(m, st, 1024); mpz_nextprime(m, m); primes += mpz_probab_prime_p(m, 25) > 0; }
    mpz_urandomb(m, st, 2048); mpz_setbit(m, 0); mpz_set_ui(e, 65537);
    for (int i = 0; i < 300; i++) { mpz_urandomb(a, st, 2000); mpz_powm(c, a, e, m); }
    mpz_urandomb(a, st, 4096); mpz_sqrt(c, a); mpz_mul(b, c, c); if (mpz_cmp(b, a) > 0) return 2;
    mpz_ui_pow_ui(a, 3, 50000); mpz_tdiv_q(c, a, m); mpz_mod(c, a, m);
    mpq_t q; mpq_init(q); mpq_set_str(q, "355/113", 10); mpq_canonicalize(q);
    mpf_t f; mpf_init2(f, 4096); mpf_sqrt_ui(f, 2);
    gmp_printf("gmp digits=%zu primes=%d q=%Qd f=%.40Ff\n", digits, primes, q, f);
    return primes == 40 ? 0 : 3;
}
