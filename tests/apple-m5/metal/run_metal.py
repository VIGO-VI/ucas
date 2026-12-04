#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run native Metal/AIR microbenchmarks on Apple M5 and fit apple_m5_metal ucas model."""
import argparse, json, os, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
BENCH = os.path.join(HERE, 'bench')
LIB = os.path.join(HERE, 'kernels.metallib')
MAN = os.path.join(HERE, 'manifest.json')

PRELUDE_CLASSES = [
    'iadd', 'logic', 'shift', 'imul', 'idiv', 'idivk', 'cmp', 'select', 'minmax',
    'bitcnt', 'conv', 'bitcast', 'fadd', 'fmul', 'fdiv', 'fsqrt', 'ftrans', 'fpow',
    'load', 'branch', 'diverge', 'barrier', 'atomic_shared', 'atomic_global', 'store',
]


def med(sh):
    g = sh['gpu_ns']
    return g['median'], (g['median_hi'] - g['median_lo']) / 2.0


def run_one(test, ref, runs, seed):
    shaders = '%s,%s,%s,%s' % (ref['a'], ref['b'], test['a'], test['b'])
    cmd = [BENCH, 'time', LIB, '--shaders', shaders,
           '--iters', str(test['iters']), '--threads', str(test['threads']),
           '--tg', str(test['tg']), '--runs', str(runs), '--seed', str(seed)]
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=True)
    d = json.loads(p.stdout)
    sh = d['shaders']
    ta_r, ea_r = med(sh[0])
    tb_r, eb_r = med(sh[1])
    ta_x, ea_x = med(sh[2])
    tb_x, eb_x = med(sh[3])
    steps_r = test['threads'] * test['iters'] * ref['A'] * ref['C']
    steps_x = test['threads'] * test['iters'] * test['A'] * test['C']
    ns_r = (tb_r - ta_r) / steps_r
    err_r = (ea_r ** 2 + eb_r ** 2) ** 0.5 / steps_r
    ns_x = (tb_x - ta_x) / steps_x
    err_x = (ea_x ** 2 + eb_x ** 2) ** 0.5 / steps_x
    if test['name'] == 'fadd':
        cost, err = 1.0, err_x / max(abs(ns_x), 1e-18)
    else:
        cost = ns_x / ns_r
        err = abs(cost) * ((err_x / max(abs(ns_x), 1e-18)) ** 2 + (err_r / max(abs(ns_r), 1e-18)) ** 2) ** 0.5
    return d, cost, err, dict(ns_ref=ns_r, ns_x=ns_x, ta_r=ta_r, tb_r=tb_r, ta_x=ta_x, tb_x=tb_x,
                              hashes=[x['output_hash'] for x in sh])


def fit_costs(manifest, res):
    costs, src = {'fadd': 1.0}, {'fadd': 'fadd'}
    prim = [t for t in manifest if t['fit'] and t['name'] in res and 'cost' in res[t['name']]]
    left = [t for t in prim if t['name'] != 'fadd']
    while left:
        done = None
        for t in left:
            unk = [c for c in t['ops'] if c not in costs]
            if len(unk) == 1:
                known = sum(n * costs[c] for c, n in t['ops'].items() if c in costs)
                costs[unk[0]] = (res[t['name']]['cost'] - known) / t['ops'][unk[0]]
                src[unk[0]] = t['name']
                done = t
                break
            if not unk:
                done = t
                break
        if done is None:
            break
        left.remove(done)
    costs['_from'] = src
    return costs


def model_text(costs):
    parts = ['%s: %.2f' % (c, max(0.0, costs[c])) for c in PRELUDE_CLASSES if c in costs]
    lines, cur = [], '  '
    for p in parts:
        if len(cur) + len(p) > 76:
            lines.append(cur.rstrip())
            cur = '  '
        cur += p + ', '
    lines.append(cur.rstrip().rstrip(','))
    return '# measured directly on Apple M5 (applegpu_g17g) via Metal/AIR\nmodel apple_m5_metal {\n%s\n}\n' % '\n'.join(lines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--runs', type=int, default=60)
    ap.add_argument('--tries', type=int, default=4)
    ap.add_argument('--max-rel-err', type=float, default=0.015)
    ap.add_argument('--only')
    ap.add_argument('--out', default=HERE)
    ap.add_argument('--skip-api', action='store_true')
    ap.add_argument('--latency', action='store_true', help='run dependent-chain lat_* benchmarks')
    args = ap.parse_args()

    out_dir = os.path.abspath(args.out)
    os.makedirs(os.path.join(out_dir, 'raw'), exist_ok=True)
    man = json.load(open(MAN))
    by = {t['name']: t for t in man}
    ref = by['fadd']
    only = set(args.only.split(',')) if args.only else None

    info = json.loads(subprocess.check_output([BENCH, 'info'], text=True))
    json.dump(info, open(os.path.join(out_dir, 'device.json'), 'w'), indent=1)

    if args.latency:
        lat_res = {}
        for t in [x for x in man if x['kind'] == 'lat' and (not only or x['name'] in only)]:
            best = None
            for attempt in range(args.tries):
                cmd = [BENCH, 'time', LIB, '--shaders', '%s,%s' % (t['a'], t['b']),
                       '--iters', str(t['iters']), '--threads', str(t['threads']),
                       '--tg', str(t['tg']), '--runs', str(args.runs), '--seed', str(1 + attempt)]
                d = json.loads(subprocess.check_output(cmd, text=True))
                ga, gb = d['shaders'][0]['gpu_ns'], d['shaders'][1]['gpu_ns']
                ea, eb = (ga['median_hi'] - ga['median_lo']) / 2.0, (gb['median_hi'] - gb['median_lo']) / 2.0
                steps = t['iters'] * t['A'] * t['C']
                ns = (gb['median'] - ga['median']) / steps
                err = (ea ** 2 + eb ** 2) ** 0.5 / steps
                if best is None or err / max(abs(ns), 1e-9) < best[2] / max(abs(best[1]), 1e-9):
                    best = (d, ns, err, ga['median'], gb['median'], attempt + 1)
                if err <= args.max_rel_err * max(abs(ns), 1e-9):
                    break
            d, ns, err, ta, tb, tries = best
            lat_res[t['name']] = dict(ns_per_op=ns, err_ns=err, ta_ns=ta, tb_ns=tb, tries=tries,
                                      ops=t['ops'], C=t['C'], A=t['A'], iters=t['iters'], note=t['note'])
            print('%-18s %7.3f +- %6.3f ns/op  (tries=%d)' % (t['name'], ns, err, tries), flush=True)
        if 'lat_fadd' in lat_res:
            ref_ns = lat_res['lat_fadd']['ns_per_op']
            for v in lat_res.values():
                v['ratio_to_lat_fadd'] = v['ns_per_op'] / ref_ns
        json.dump(lat_res, open(os.path.join(out_dir, 'latency.json'), 'w'), indent=1)
        return

    api = {}
    if not args.skip_api:
        api = json.loads(subprocess.check_output([BENCH, 'api', LIB, '--runs', str(args.runs)], text=True))
        json.dump(api, open(os.path.join(out_dir, 'api.json'), 'w'), indent=1)
        print('API timings (ns):', api, flush=True)

    res = {}
    for t in man:
        name = t['name']
        if t['kind'] == 'lat':
            continue
        if only and name not in only:
            continue
        t0 = time.time()
        best = None
        for attempt in range(args.tries):
            d, cost, err, tp = run_one(t, ref, args.runs, seed=1 + attempt)
            if best is None or err / max(abs(cost), 1e-9) < best[2] / max(abs(best[1]), 1e-9):
                best = (d, cost, err, tp)
            if err <= args.max_rel_err * max(abs(cost), 1e-9):
                break
        d, cost, err, tp = best
        res[name] = dict(cost=cost, err=err, tries=attempt + 1, tp=tp, ops=t['ops'], note=t['note'])
        json.dump(d, open(os.path.join(out_dir, 'raw', name + '.json'), 'w'))
        print('%-24s %8.3f +- %.3f  (%.1fs, tries=%d)' % (name, cost, err, time.time() - t0, attempt + 1), flush=True)
        json.dump(res, open(os.path.join(out_dir, 'results.json'), 'w'), indent=1)

    costs = fit_costs(man, res)
    json.dump({k: (v if k == '_from' else float(v)) for k, v in costs.items()},
              open(os.path.join(out_dir, 'costs.json'), 'w'), indent=1)
    mtxt = model_text(costs)
    open(os.path.join(out_dir, 'model.ucas'), 'w').write(mtxt)

    lines = ['# Apple M5 Native Metal / AIR Calibration Report\n\n',
             'Device: `%s` (`%s`), `MTLCommandBuffer` GPU timestamps, `%d` ABBA-mirrored cycles per test.\n\n'
             % (info['name'], info['architecture'], args.runs)]
    if api:
        lines.append('## Metal API Overhead\n\n| metric | ns |\n|---|---:|\n')
        for k, v in api.items():
            lines.append('| %s | %.1f |\n' % (k, v))
        lines.append('\n')
    lines.append('## Fitted Classes\n\n| class | metal | from test |\n|---|---:|---|\n')
    src = costs.get('_from', {})
    for c in PRELUDE_CLASSES:
        if c in costs:
            lines.append('| %s | %.3f | %s |\n' % (c, costs[c], src.get(c, '')))
    for c in sorted(k for k in costs if k not in PRELUDE_CLASSES and k != '_from'):
        lines.append('| %s | %.3f | %s |\n' % (c, costs[c], src.get(c, '')))
    lines.append('\n## All Native Metal Tests\n\n| test | cost | err | tries | ref_step_ns | x_step_ns | note |\n|---|---:|---:|---:|---:|---:|---|\n')
    for t in man:
        r = res.get(t['name'])
        if not r:
            continue
        lines.append('| %s | %.3f | %.3f | %d | %.6f | %.6f | %s |\n' % (
            t['name'], r['cost'], r['err'], r['tries'], r['tp']['ns_ref'], r['tp']['ns_x'], r['note']))
    lines.append('\n## Model\n\n```\n%s```\n' % mtxt)
    open(os.path.join(out_dir, 'report.md'), 'w').write(''.join(lines))
    print('\n' + mtxt)
    print('Report:', os.path.join(out_dir, 'report.md'))


if __name__ == '__main__':
    main()
