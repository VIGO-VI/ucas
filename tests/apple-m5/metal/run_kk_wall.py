#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Wall-clock primary calibration on Apple Silicon via KosmicKrisp (Mesa).

KosmicKrisp reports 0 ns for GPU timestamps (vkCmdWriteTimestamp fires at CB end),
which causes --reps auto to loop infinitely. With --reps 1 and wall_ns_per_sample
over --runs 60 interleaved submissions at iters_scale=8 (~2.35 ms A/2A delta), CPU
submit-to-fence wall deltas recover cost ratios cleanly without GPU timestamps.
"""
import argparse, json, os, subprocess, time

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_GT = os.path.abspath(os.path.join(HERE, '..', '..', 'gt1030'))

PUSH = ['seed=u32:1', 'k=u32:2654435769', 'k2=u32:5', 'kf=f32:1.0000001', 'kf2=f32:0.5']

PRELUDE = dict(iadd=1, logic=1, shift=2, imul=3, idiv=28.5, idivk=8.75, cmp=2.375, select=1.625, minmax=1,
               bitcnt=3, conv=3, bitcast=0, fadd=1, fmul=1, fdiv=3, fsqrt=4, ftrans=4, fpow=8, f64=32.375,
               load=6.875, branch=6.25, diverge=14.375, barrier=9.125, atomic_shared=6.625, atomic_global=50,
               store=15)

SKIP = {
    'dadd', 'dmul', 'dfma', 'ddiv', 'dsqrt', 'f32_f64_roundtrip',
    'sg_partition', 'sg_partitioned_add', 'clock_read', 'clock_realtime_read',
    'atomic_global_u64', 'atomic_shared_f32', 'branch_expect_m8',
}

EXTRA_TESTS = {
    'isub', 'xor_add', 'and_add', 'or_add', 'fmad_precise', 'udot4x8_emul', 'sdot4x8',
    'branch_uniform_m8', 'branch_divergent_m8', 'store_shared',
}


def med_wall(sh):
    t = sh['wall_ns_per_sample']
    return t['median'], (t['median_hi'] - t['median_lo']) / 2.0


def sp_cmd(sp, loader, device, shaders, iters, extra):
    cmd = [sp, '--loader', loader, '--device', str(device)] + shaders
    cmd += ['--push', 'iters=u32:%d' % iters]
    for p in PUSH:
        cmd += ['--push', p]
    cmd += ['--bind', '0.0=fill=noise', '--buffer-size', '32M', '--size', '65536']
    return cmd + extra


def run_sp(cmd, log, gt_dir):
    with open(log, 'w') as fh:
        fh.write(' '.join(cmd) + '\n')
        fh.flush()
        try:
            p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=fh, text=True, cwd=gt_dir, timeout=90)
        except subprocess.TimeoutExpired:
            fh.write('\nTIMEOUT after 90s\n')
            return None
    if p.returncode:
        return None
    try:
        return json.loads(p.stdout)
    except json.JSONDecodeError:
        return None


def throughput_wall(test, d, reft):
    sh = d['shaders']
    C, A = test['chains'], test['unroll'][0]
    out = {}
    for key, i0 in (('ref', 0), ('x', 2)):
        ta, ea = med_wall(sh[i0])
        tb, eb = med_wall(sh[i0 + 1])
        inv = sh[i0]['invocations_per_rep']
        c, a = (reft['chains'], reft['unroll'][0]) if key == 'ref' else (C, A)
        steps = inv * test['iters'] * a * c
        out[key] = dict(ns=(tb - ta) / steps, err=(ea * ea + eb * eb) ** 0.5 / steps, ta=ta, tb=tb, inv=inv)
    return out


def fit_costs(tests_by_name, res):
    costs, src = {'fadd': 1.0}, {'fadd': 'fadd'}
    prim = [t for t in tests_by_name.values() if t['fit'] and t['name'] in res and 'cost' in res[t['name']]]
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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--sp', default=os.path.expanduser('~/ScarletNX/build/rel/snx-shaderperf'))
    ap.add_argument('--loader', default='/opt/homebrew/lib/libvulkan.1.dylib')
    ap.add_argument('--device', default='0')
    ap.add_argument('--gt', default=DEFAULT_GT)
    ap.add_argument('--out', default=os.path.join(HERE, 'out-kk'))
    ap.add_argument('--runs', type=int, default=60)
    ap.add_argument('--tries', type=int, default=3)
    ap.add_argument('--iters-scale', type=int, default=8)
    ap.add_argument('--max-rel-err', type=float, default=0.025)
    ap.add_argument('--only')
    args = ap.parse_args()

    gt_dir = os.path.abspath(args.gt)
    out_dir = os.path.abspath(args.out)
    man = json.load(open(os.path.join(gt_dir, 'manifest.json')))
    by = {t['name']: t for t in man['tests']}
    only = set(args.only.split(',')) if args.only else None

    targets = []
    for t in man['tests']:
        if t['kind'] not in ('alu', 'mem', 'branch'):
            continue
        if t['name'] in SKIP:
            continue
        if only:
            if t['name'] in only:
                targets.append(t)
        elif t['fit'] or t['name'] in EXTRA_TESTS:
            targets.append(t)

    for t in targets:
        t['iters'] *= args.iters_scale

    os.makedirs(os.path.join(out_dir, 'raw'), exist_ok=True)
    res = {}
    rf = by['fadd']

    for test in targets:
        name = test['name']
        r = res.setdefault(name, {})
        shaders = [os.path.join(gt_dir, rf['files']['a']), os.path.join(gt_dir, rf['files']['b']),
                   os.path.join(gt_dir, test['files']['a']), os.path.join(gt_dir, test['files']['b'])]
        extra = ['--reps', '1', '--runs', str(args.runs), '--warmup', '10', '--warmup-ms', '200',
                 '--no-calibrate', '--no-smi', '--samples-out', '--json', '--quiet'] + test['args']
        for v in test['vkext']:
            extra += ['--ext', v]

        t0 = time.time()
        best = None
        for attempt in range(args.tries):
            d = run_sp(sp_cmd(args.sp, args.loader, args.device, shaders, test['iters'], extra),
                       os.path.join(out_dir, 'raw', name + '.log'), gt_dir)
            if d is None:
                break
            tp = throughput_wall(test, d, rf)
            if abs(tp['x']['ns']) < 1e-18 or abs(tp['ref']['ns']) < 1e-18:
                best = (d, 0.0, 0.0, tp)
                break
            if name == 'fadd':
                cost, err = 1.0, tp['x']['err'] / abs(tp['x']['ns'])
            else:
                cost = tp['x']['ns'] / tp['ref']['ns']
                err = abs(cost) * ((tp['x']['err'] / abs(tp['x']['ns'])) ** 2 +
                                   (tp['ref']['err'] / abs(tp['ref']['ns'])) ** 2) ** 0.5
            if best is None or err / max(abs(cost), 1e-9) < best[2] / max(abs(best[1]), 1e-9):
                best = (d, cost, err, tp)
            if err <= args.max_rel_err * max(abs(cost), 1e-9):
                break
        if best is None:
            logp = os.path.join(out_dir, 'raw', name + '.log')
            r['error'] = open(logp).read()[-1000:] if os.path.exists(logp) else 'failed'
            print('%-24s FAILED' % name, flush=True)
            continue
        d, r['cost'], r['err'], tp = best
        r['tries'] = attempt + 1
        r['tp'] = tp
        json.dump(d, open(os.path.join(out_dir, 'raw', name + '.json'), 'w'))
        print('%-24s %8.3f +- %.3f  (%.1fs)' % (name, r['cost'], r['err'], time.time() - t0), flush=True)
        json.dump(res, open(os.path.join(out_dir, 'results.json'), 'w'), indent=1)

    costs = fit_costs(by, res)
    json.dump({k: (v if k == '_from' else float(v)) for k, v in costs.items()},
              open(os.path.join(out_dir, 'costs.json'), 'w'), indent=1)

    lines = ['# Apple M5 calibration via KosmicKrisp (Mesa 26.3.1, wall-clock)\n\n',
             'Measured with `--reps 1 --runs %d --iters-scale %d` using `wall_ns_per_sample` medians '
             '(KosmicKrisp reports 0 ns for GPU timestamps).\n\n' % (args.runs, args.iters_scale),
             '## Fitted classes\n\n| class | cost |\n|---|---:|\n']
    for c in PRELUDE:
        if c in costs:
            lines.append('| %s | %.3f |\n' % (c, costs[c]))
    lines.append('\n## Measured tests\n\n| test | cost | err |\n|---|---:|---:|\n')
    for t in targets:
        r = res.get(t['name'], {})
        if 'cost' in r:
            lines.append('| %s | %.3f | %.3f |\n' % (t['name'], r['cost'], r['err']))
        else:
            lines.append('| %s | FAILED | |\n' % t['name'])
    open(os.path.join(out_dir, 'report.md'), 'w').write(''.join(lines))
    print('Done. Wrote', os.path.join(out_dir, 'report.md'))


if __name__ == '__main__':
    main()
