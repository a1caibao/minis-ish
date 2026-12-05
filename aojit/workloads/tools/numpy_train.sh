# numpy recording workload: doc/numpy_train.sh of ish-arm64 (pandas, pdf/pptx generation, Pillow), checked.
sh /tmp/aojit/doc/numpy_train.sh > /tmp/numpy.out 2>&1 || { echo "FAIL numpy: exit $?"; tail -5 /tmp/numpy.out; }
python3 -c "
import numpy as np
a = np.random.default_rng(1).random((600, 600)); b = a @ a.T; np.linalg.eigvalsh(b[:200, :200]); np.fft.fft2(a)
s = np.sort(a, axis=None); u = np.unique((a * 100).astype(int)); m = a[a > 0.5].mean(); np.cumsum(a, axis=1)
x = np.linspace(0, 10, 10**6); np.sin(x) ** 2 + np.cos(x) ** 2; np.histogram(a, bins=50); np.einsum('ij,jk->ik', a[:100], a[:, :100])
print('numpy ok', u.size)" || echo "FAIL numpy: core ops"
echo numpy-train-ok
