#!/usr/bin/env python3
"""images.json helper for the AOJIT jobs.

  aojit.py plan <batch|all> [image...]   GitHub matrix JSON: one entry per group
  aojit.py group-images <group>          images of a group, space-separated
  aojit.py group <group> <field>         apk | setup | certs | batch
  aojit.py image <image> <field>         pkg | module | workload | ok | min | bundled | name | batch | group
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
M = json.load(open(os.path.join(HERE, 'images.json')))
G, I = M['groups'], M['images']


def image_field(name, field):
    i = I[name]
    if field == 'batch':
        return G[i['group']]['batch']
    if field == 'name':
        return i.get('name', name)
    if field == 'bundled':
        return '1' if i.get('bundled') else '0'
    if field == 'timeout':
        return str(i.get('timeout', 1800))
    if field == 'min':
        return str(i.get('min', 200))
    return str(i.get(field, ''))


def plan(batch, images):
    if images:
        bad = [x for x in images if x not in I]
        if bad:
            sys.exit(f"unknown image(s): {' '.join(bad)}")
        chosen = images
    else:
        if batch != 'all' and batch not in M['batches']:
            sys.exit(f"unknown batch {batch}")
        chosen = [n for n in I if batch == 'all' or G[I[n]['group']]['batch'] == batch]
    groups = {}
    for n in chosen:
        groups.setdefault(I[n]['group'], []).append(n)
    inc = []
    for g, v in groups.items():
        if G[g].get('split'):   # heavy group: one job per image, each with its own job time budget
            inc += [{'job': f'{g}-{n}' if len(v) > 1 or n != g else g, 'group': g, 'images': n, 'batch': G[g]['batch']}
                    for n in v]
        else:
            inc.append({'job': g, 'group': g, 'images': ' '.join(v), 'batch': G[g]['batch']})
    return {'include': inc}


def main():
    a = sys.argv[1:]
    if not a:
        sys.exit(__doc__)
    if a[0] == 'plan':
        print(json.dumps(plan(a[1], [x for x in a[2:] if x])))
    elif a[0] == 'group-images':
        print(' '.join(n for n in I if I[n]['group'] == a[1]))
    elif a[0] == 'group':
        v = G[a[1]].get(a[2], '')
        print('1' if v is True else ('0' if v is False else v))
    elif a[0] == 'image':
        print(image_field(a[1], a[2]))
    else:
        sys.exit(__doc__)


if __name__ == '__main__':
    main()
