# PyYAML C extension / libyaml recording workload: CSafeLoader / CDumper over config-like and big documents.
python3 - <<'PY' || echo "FAIL yaml: python"
import yaml, random
from yaml import CSafeLoader, CSafeDumper, CLoader, CDumper
random.seed(3)
cfg = {'version': 3, 'services': {f'svc{i}': {'image': f'repo/app:{i}', 'ports': [f'{8000 + i}:80'], 'env': {'A': 'x' * i, 'B': i * 1.5},
        'command': ['sh', '-c', 'echo hi'], 'enabled': i % 2 == 0, 'tags': None} for i in range(300)}}
for _ in range(10):
    s = yaml.dump(cfg, Dumper=CSafeDumper, sort_keys=False)
    assert yaml.load(s, Loader=CSafeLoader) == cfg
big = [{'id': i, 'name': f'n{i}', 'v': random.random(), 'nested': {'list': list(range(i % 20)), 'text': 'multi\nline ü'}} for i in range(20000)]
s = yaml.dump(big, Dumper=CDumper, default_flow_style=False, allow_unicode=True)
assert len(yaml.load(s, Loader=CLoader)) == 20000
docs = list(yaml.load_all('---\na: 1\n---\nb: [1, 2]\n---\nc: &x {k: v}\nd: *x\n' * 500, Loader=CSafeLoader))
assert len(docs) == 1500
for ev in yaml.parse(yaml.dump(big[:2000], Dumper=CDumper, allow_unicode=True), Loader=CSafeLoader): pass
try:
    yaml.load('a: [1, 2\nb: 3', Loader=CSafeLoader); raise SystemExit('FAIL yaml: bad yaml accepted')
except yaml.YAMLError: pass
print('yaml ok')
PY
echo yaml-train-ok
