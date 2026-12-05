#!/usr/bin/env python3
"""Collect the recording jobs' results and create / update the release aojit-<abi>.

usage: publish.py <artifacts dir> <work dir>
  env GITHUB_REPOSITORY, GITHUB_SHA, GITHUB_RUN_ID, GH_TOKEN (gh CLI), DRY_RUN=1 to skip the upload,
      REPLACE=1 to rebuild the release from this run alone (old images, tarballs and manifest dropped)

Assets of aojit-<abi>:
  aojit-<abi>-<batch>-S.tar.zst   the .S images of one batch (zstd -19); split into .partNN when > 1.9 GB
  manifest.json                   every image in the release (merged across runs)
  SHA256SUMS                      sha256 of the assets above
A run that records only some images of a batch overlays them on the batch tarball already in the
release, so a partial re-record never drops the rest of the batch (unless REPLACE=1).
alpine_snapshot in manifest.json: when the recording rootfs was upgraded to the Alpine repo
(apk upgrade --available) and the resulting base package versions.
"""
import glob
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
M = json.load(open(os.path.join(HERE, 'images.json')))
SPLIT = 1900 * 1024 * 1024
REPO = os.environ.get('GITHUB_REPOSITORY', 'doimty/minis-ish')
DRY = os.environ.get('DRY_RUN') == '1'
REPLACE = os.environ.get('REPLACE') in ('1', 'true')
CORE = ('musl', 'busybox', 'zlib', 'libcrypto3', 'libssl3', 'apk-tools', 'alpine-baselayout', 'ca-certificates-bundle')


def pkgver(line):
    """'musl-1.2.5-r12' -> ('musl', '1.2.5-r12')"""
    parts = line.rsplit('-', 2)
    return parts[0], parts[1] + '-' + parts[2]


def snapshot(art):
    snaps = [json.load(open(p)) for p in glob.glob(os.path.join(art, '**', 'snapshot.json'), recursive=True)]
    if not snaps:
        return None
    vers = {}
    for s in snaps:
        for line in s['packages']:
            n, v = pkgver(line)
            vers.setdefault(n, set()).add(v)
    dates = sorted(s['date'] for s in snaps)
    return {
        'date': dates[0][:10],
        'upgraded_at': [dates[0], dates[-1]],
        'rootfs': f"alpine-minirootfs-{M['alpine']['release']}-{M['alpine']['arch']} + apk upgrade --available",
        'repositories': sorted({r for s in snaps for r in s['repositories']}),
        'base': {n: sorted(v)[0] for n, v in sorted(vers.items())},
        'core': {n: sorted(vers[n])[0] for n in CORE if n in vers},
        'inconsistent': {n: sorted(v) for n, v in sorted(vers.items()) if len(v) > 1},
        'groups': sorted(s['group'] for s in snaps),
    }


def sh(*args, check=True, capture=False):
    print('+', ' '.join(args), flush=True)
    r = subprocess.run(args, check=check, text=True, capture_output=capture)
    return r.stdout if capture else r.returncode


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for b in iter(lambda: f.read(1 << 22), b''):
            h.update(b)
    return h.hexdigest()


def main():
    art, work = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    os.makedirs(work, exist_ok=True)
    new, failed = {}, {}
    for st in glob.glob(os.path.join(art, '**', 'stats.json'), recursive=True):
        s = json.load(open(st))
        s['dir'] = os.path.dirname(st)
        new[s['image']] = s
    for err in glob.glob(os.path.join(art, '**', 'error.txt'), recursive=True):
        failed[os.path.basename(os.path.dirname(err))] = open(err).read().strip()
    for err in glob.glob(os.path.join(art, '**', 'group-error.txt'), recursive=True):
        failed['group ' + os.path.basename(os.path.dirname(err)).replace('aojit-', '')] = open(err).read().strip()
    if not new:
        print('no image was recorded; failures:', json.dumps(failed, indent=1))
        sys.exit(1)
    abis = {s['abi'] for s in new.values()}
    if len(abis) != 1:
        sys.exit(f'images of several abis in one run: {abis}')
    abi = abis.pop()
    tag = f'aojit-{abi}'
    print(f'{len(new)} images recorded, {len(failed)} failed, abi {abi}')

    exists = sh('gh', 'release', 'view', tag, '-R', REPO, check=False) == 0
    snap = snapshot(art)
    old_assets = []
    old = {'images': {}}
    old_sums = {}
    dl = os.path.join(work, 'old')
    os.makedirs(dl, exist_ok=True)
    if exists:
        info = json.loads(sh('gh', 'release', 'view', tag, '-R', REPO, '--json', 'assets', capture=True))
        old_assets = [a['name'] for a in info['assets']]
    if exists and not REPLACE:
        for n in ('manifest.json', 'SHA256SUMS'):
            if n in old_assets:
                sh('gh', 'release', 'download', tag, '-R', REPO, '-p', n, '-D', dl, '--clobber')
        if os.path.exists(os.path.join(dl, 'manifest.json')):
            old = json.load(open(os.path.join(dl, 'manifest.json')))
        if os.path.exists(os.path.join(dl, 'SHA256SUMS')):
            for line in open(os.path.join(dl, 'SHA256SUMS')):
                h, n = line.split()
                old_sums[n.lstrip('*')] = h

    if snap is None:
        snap = old.get('alpine_snapshot')
    images = dict(old.get('images', {}))
    batches = sorted({s['batch'] for s in new.values()})
    upload, delete = [], []
    for b in batches:
        d = os.path.join(work, 'S', b)
        os.makedirs(d, exist_ok=True)
        base = f'aojit-{abi}-{b}-S.tar.zst'
        parts = sorted(a for a in old_assets if a == base or a.startswith(base + '.part'))
        if parts and not REPLACE:   # overlay on what the release already has for this batch
            for p in parts:
                sh('gh', 'release', 'download', tag, '-R', REPO, '-p', p, '-D', dl, '--clobber')
            with open(os.path.join(work, 'old.tar.zst'), 'wb') as out:
                for p in parts:
                    with open(os.path.join(dl, p), 'rb') as f:
                        shutil.copyfileobj(f, out)
            sh('sh', '-c', f'zstd -dc "{work}/old.tar.zst" | tar -xf - -C "{d}"')
        for name, s in new.items():
            if s['batch'] != b:
                continue
            prev = images.get(name)
            if prev and os.path.exists(os.path.join(d, prev['file'])):
                os.remove(os.path.join(d, prev['file']))
            shutil.copy(os.path.join(s['dir'], s['file']), os.path.join(d, s['file']))
        out = os.path.join(work, base)
        sh('sh', '-c', f'cd "{d}" && ls aot_*.S | sort | tar -cf - -T - | zstd -19 -T0 -q -o "{out}" -f')
        size = os.path.getsize(out)
        new_parts = [out]
        if size > SPLIT:
            sh('split', '-b', str(SPLIT), '-d', '-a', '2', out, out + '.part')
            os.remove(out)
            new_parts = sorted(glob.glob(out + '.part*'))
        names = [os.path.basename(p) for p in new_parts]
        delete += [p for p in parts if p not in names]
        upload += new_parts
        for p in new_parts:
            old_sums.pop(os.path.basename(p), None)
        for p in parts:
            old_sums.pop(p, None)

    now = time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())
    for name, s in new.items():
        images[name] = {k: s[k] for k in ('image', 'batch', 'group', 'file', 'symbol', 'package', 'version', 'bundled',
                                          'module', 'module_match', 'build_id', 'family', 'abi', 'translations',
                                          's_size', 'sha256', 'ios_o_size', 'workload')}
        images[name]['partial'] = bool(s.get('partial'))
        images[name].update(recorded_at=now, run_id=os.environ.get('GITHUB_RUN_ID'),
                            commit=os.environ.get('GITHUB_SHA'))
    missing = sorted(n for n in M['images'] if n not in images)
    manifest = {
        'abi': abi, 'tag': tag, 'ish': M['ish'], 'alpine': M['alpine'], 'alpine_snapshot': snap, 'updated_at': now,
        'complete': not missing, 'missing': missing,
        'assets': {b: f'aojit-{abi}-{b}-S.tar.zst' for b in sorted({i['batch'] for i in images.values()})},
        'images': dict(sorted(images.items())),
    }
    mpath = os.path.join(work, 'manifest.json')
    json.dump(manifest, open(mpath, 'w'), indent=1, ensure_ascii=False)
    upload.append(mpath)
    sums = dict(old_sums)
    sums.pop('manifest.json', None)
    for p in upload:
        sums[os.path.basename(p)] = sha256(p)
    spath = os.path.join(work, 'SHA256SUMS')
    with open(spath, 'w') as f:
        for n in sorted(sums):
            f.write(f'{sums[n]}  {n}\n')
    upload.append(spath)
    if REPLACE:   # drop every old asset this run does not re-upload (e.g. a batch with no image left)
        names = {os.path.basename(p) for p in upload}
        delete = sorted(set(delete) | {a for a in old_assets if a not in names})

    lines = [f'AOJIT 镜像，abi `{abi}`，录制自 [OpenMinis/ish-arm64](https://github.com/OpenMinis/ish-arm64) '
             f'`{M["ish"]["commit"][:12]}`，Alpine {M["alpine"]["branch"]} aarch64'
             + (f'（rootfs 于 {snap["date"]} apk upgrade 到当日仓库版本：'
                + '、'.join(f'{n} {v}' for n, v in snap['core'].items() if n in CORE[:5]) + '）' if snap else '') + '。',
             '', f'状态：{"完整" if not missing else "未完成（预发布）"}；已有 {len(images)} 个镜像，'
             f'缺 {len(missing)} 个。用法见仓库 aojit/README.md。', '',
             '| 镜像 | 批次 | 包 | 翻译数 | .S 大小 | build-id |', '|---|---|---|---:|---:|---|']
    for n, i in sorted(images.items(), key=lambda kv: (kv[1]['batch'], kv[0])):
        lines.append(f"| `{i['file']}`{'（部分）' if i.get('partial') else ''} | {i['batch']} | {i['package']}-{i['version']} | {i['translations']} | "
                     f"{i['s_size'] / 1048576:.1f} MB | `{(i['build_id'] or '-')[:12]}` |")
    if missing:
        lines += ['', '尚未录制：' + ' '.join(f'`{m}`' for m in missing)]
    if failed:
        lines += ['', '本次失败：'] + [f'- `{k}`: {v}' for k, v in sorted(failed.items())]
    notes = os.path.join(work, 'notes.md')
    open(notes, 'w').write('\n'.join(lines) + '\n')
    print(open(notes).read())
    for p in upload:
        print(f'asset {os.path.basename(p)} {os.path.getsize(p)} bytes')
    if DRY:
        return
    pre = 'true' if missing else 'false'
    if not exists:
        sh('gh', 'release', 'create', tag, '-R', REPO, '--target', os.environ.get('GITHUB_SHA', 'main'),
           '--title', f'AOJIT images (abi {abi})', '--notes-file', notes, '--latest=false',
           *(['--prerelease'] if missing else []))
    else:
        sh('gh', 'release', 'edit', tag, '-R', REPO, '--notes-file', notes, f'--prerelease={pre}', '--latest=false')
    for a in delete:
        sh('gh', 'release', 'delete-asset', tag, a, '-R', REPO, '-y', check=False)
    sh('gh', 'release', 'upload', tag, '-R', REPO, '--clobber', *upload)


if __name__ == '__main__':
    main()
