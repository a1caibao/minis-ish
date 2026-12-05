# numpy recording workload (light): core array ops (linalg, fft, sort, unique, ufuncs, histogram,
# einsum) and a small pandas group-by / CSV round trip.
python3 -c "
import numpy as np
a = np.random.default_rng(1).random((300, 300)); b = a @ a.T; np.linalg.eigvalsh(b[:100, :100]); np.linalg.solve(b[:50, :50] + 50 * np.eye(50), np.ones(50)); np.fft.fft2(a)
s = np.sort(a, axis=None); u = np.unique((a * 100).astype(int)); m = a[a > 0.5].mean(); np.cumsum(a, axis=1)
x = np.linspace(0, 10, 10**5); np.sin(x) ** 2 + np.cos(x) ** 2; np.histogram(a, bins=50); np.einsum('ij,jk->ik', a[:50], a[:, :50])
np.where(a > 0.5, a, 0).sum(axis=0); np.argsort(a[0]); np.percentile(a, [5, 50, 95]); a.astype(np.float32).round(2).tolist()[:1]
print('numpy ok', u.size)" || echo "FAIL numpy: core ops"
python3 -c "
import pandas as pd, numpy as np, io
df = pd.DataFrame({'k': np.arange(5000) % 17, 'v': np.random.default_rng(2).random(5000), 's': [f'r{i}' for i in range(5000)]})
g = df.groupby('k')['v'].agg(['mean', 'sum', 'count']); b = io.StringIO(); df.to_csv(b, index=False); b.seek(0)
d2 = pd.read_csv(b); d2['d'] = pd.to_datetime('2026-01-01') + pd.to_timedelta(d2.index, unit='h'); d2.set_index('d').resample('D')['v'].mean()
print('pandas ok', len(g))" || echo "FAIL numpy: pandas"
echo numpy-train-ok
