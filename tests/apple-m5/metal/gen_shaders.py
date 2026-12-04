#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Generate native Metal (.metal -> .air -> .metallib) microbenchmark kernels."""
import json, os, subprocess

HERE = os.path.dirname(os.path.abspath(__file__))

HEADER = """#include <metal_stdlib>
#include <metal_simdgroup>
#include <metal_simdgroup_matrix>
using namespace metal;

struct PushConst {
    uint iters;
    uint seed;
    uint k;
    uint k2;
    float kf;
    float kf2;
    uint pad0;
    uint pad1;
};

// API overhead minimal kernels
kernel void api_nop_a(device const uint *inb [[buffer(0)]],
                      device uint *outb [[buffer(1)]],
                      constant PushConst &pc [[buffer(2)]],
                      uint gid [[thread_position_in_grid]]) {
    if (gid == 0 && pc.iters == 0xdeadbeefu) outb[0] = inb[0];
}

kernel void api_nop_b(device const uint *inb [[buffer(0)]],
                      device uint *outb [[buffer(1)]],
                      constant PushConst &pc [[buffer(2)]],
                      uint gid [[thread_position_in_grid]]) {
    if (gid == 0 && pc.iters == 0xcafebabeu) outb[0] = inb[1];
}

struct VsOut {
    float4 pos [[position]];
    float4 col;
};

vertex VsOut api_vs_min(uint vid [[vertex_id]]) {
    VsOut o;
    float2 p = float2((vid == 1) ? 3.0f : -1.0f, (vid == 2) ? 3.0f : -1.0f);
    o.pos = float4(p, 0.0f, 1.0f);
    o.col = float4(0.25f, 0.5f, 0.75f, 1.0f);
    return o;
}

fragment float4 api_fs_min_a(VsOut in [[stage_in]]) {
    return in.col;
}

fragment float4 api_fs_min_b(VsOut in [[stage_in]]) {
    return in.col * float4(0.99f, 1.0f, 1.01f, 1.0f);
}
"""

TYPES = {
    'uint': ('uint', 's * 0x9e3779b1u + {i}u * 0x85ebca6bu + 1u', '{x}'),
    'int': ('int', 'int(s * 0x9e3779b1u + {i}u * 0x85ebca6bu) | 1', 'uint({x})'),
    'float': ('float', '1.0f + float(s & 255u) * 1e-4f + float({i}) * 1e-3f', 'as_type<uint>({x})'),
    'half': ('half', 'half(1.0f) + half(s & 63u) * half(1e-3f) + half({i}) * half(1e-2f)', 'uint(as_type<ushort>({x}))'),
    'ushort': ('ushort', 'ushort((s + {i}u * 977u) | 1u)', 'uint({x})'),
    'u64': ('ulong', 'ulong(s) * 0x9e3779b97f4a7c15ul + ulong({i}) + 1ul', 'uint({x} ^ ({x} >> 32))'),
}

TESTS = []


def add_test(name, step, ops, ty='uint', fit=False, C=8, A=8, iters=552, kind='alu',
             tg=128, threads=65536, pre='', pre_iter='', post='', post_loop='',
             body=None, prestep='', poststep='', decls='', pragma='', note=''):
    ring = any(p in (step or '') for p in ('{b}', '{c}', '{d}'))
    TESTS.append(dict(
        name=name, step=step, ops=ops, ty=ty, fit=fit, C=C, A=A, iters=iters, kind=kind,
        tg=tg, threads=threads, pre=pre, pre_iter=pre_iter, post=post, post_loop=post_loop,
        body=body, prestep=prestep, poststep=poststep, decls=decls, pragma=pragma, note=note, ring=ring
    ))


# --- Core ucas compute classes (matching gen.py) ---
add_test('fadd', '{a} + {b}', {'fadd': 1}, ty='float', fit=True, iters=552)
add_test('fmul', '{a} * {b}', {'fmul': 1}, ty='float', fit=True, iters=552)
add_test('ffma', 'fma({a}, {b}, {c})', {'fmul': 1}, ty='float', iters=552)
add_test('fmad_precise', '{a} * {b} + {c}', {'fmul': 1, 'fadd': 1}, ty='float', iters=184,
         pragma='#pragma clang fp contract(off)\n',
         note='contract(off): tests whether Apple GPU separates mul+add when contraction is forbidden')
add_test('iadd', '{a} + {b}', {'iadd': 1}, fit=True, iters=1104)
add_test('isub', '{b} - {a}', {'iadd': 1}, iters=552)
add_test('xor_add', '({a} ^ {b}) + k', {'logic': 1, 'iadd': 1}, fit=True, iters=552)
add_test('and_add', '({a} & {b}) + k', {'logic': 1, 'iadd': 1}, iters=552)
add_test('or_add', '({a} | {b}) + k', {'logic': 1, 'iadd': 1}, iters=552)
add_test('shl_var', '{a} << {b}', {'shift': 1}, fit=True, iters=552)
add_test('shr_var', '{a} >> {b}', {'shift': 1}, iters=552)
add_test('imul', '{a} * {b}', {'imul': 1}, fit=True, iters=552)
add_test('imad', '{a} * {b} + {c}', {'imul': 1, 'iadd': 1}, iters=552)
add_test('umulhi', 'mulhi({a}, {b}) + k', {'x_imulhi': 1, 'iadd': 1}, fit=True, iters=552,
         note='Native Metal mulhi(uint, uint) vs SPIRV-Cross umulExtended')
add_test('udiv', '({a} / ({b} | 1u)) + k', {'idiv': 1, 'iadd': 1}, fit=True, iters=96)
add_test('sdiv', '({a} / ({b} | 1)) + ki', {'idiv': 1, 'iadd': 1}, ty='int', iters=96)
add_test('udiv_const', '({a} / 7u) + {b}', {'idivk': 1, 'iadd': 1}, fit=True, iters=192)
add_test('cmp_select', '({a} < {b}) ? {c} : {d}', {'cmp': 1, 'select': 1}, fit=True, iters=552)
add_test('select', 'p{u4} ? {b} : {c}', {'select': 1}, fit=True, iters=552,
         pre='bool p0 = (s & 1u) != 0u, p1 = (s & 2u) != 0u, p2 = (s & 4u) != 0u, p3 = (s & 8u) != 0u;')
add_test('umin_add', 'min({a} + k, {b})', {'minmax': 1, 'iadd': 1}, fit=True, iters=552)
add_test('bitcount', 'popcount({a}) + {b}', {'bitcnt': 1, 'iadd': 1}, fit=True, iters=552)
add_test('f2u2f', 'float(uint({a} * 1000.0f)) + {b}', {'conv': 2, 'fmul': 1, 'fadd': 1}, ty='float', fit=True, iters=276)
add_test('bitcast', 'as_type<float>(as_type<uint>({a}) + as_type<uint>({b}))', {'bitcast': 3, 'iadd': 1}, ty='float', fit=True, iters=552)
add_test('fdiv', 'kf2 / ({a} + {b})', {'fdiv': 1, 'fadd': 1}, ty='float', fit=True, iters=276)
add_test('fsqrt', 'sqrt({a})', {'fsqrt': 1}, ty='float', fit=True, iters=276)
add_test('exp2', 'exp2({a})', {'ftrans': 1}, ty='float', fit=True, iters=276)
add_test('log2', 'log2({a})', {'ftrans': 1}, ty='float', iters=276)
add_test('sin', 'sin({a})', {'ftrans': 1}, ty='float', iters=128)
add_test('pow', 'pow({a}, {b})', {'fpow': 1}, ty='float', fit=True, iters=128)
add_test('u64_add', '{a} + {b}', {'x_i64add': 1}, ty='u64', iters=256)
add_test('u64_mul', '{a} * {b}', {'x_i64mul': 1}, ty='u64', iters=128)

# --- Memory / atomics / barriers ---
SH_PRE = ('threadgroup uint sh[4096 + 64];\n'
          '    for (uint q = lid; q < 4096u + 64u; q += 128u) sh[q] = s + q;\n'
          '    threadgroup_barrier(mem_flags::mem_threadgroup);')
SH_PRE_AT = ('threadgroup atomic_uint sha[4096 + 64];\n'
             '    for (uint q = lid; q < 4096u + 64u; q += 128u) atomic_store_explicit(&sha[q], s + q, memory_order_relaxed);\n'
             '    threadgroup_barrier(mem_flags::mem_threadgroup);')

add_test('load_dram', '{a} + inb[ib + {u}u * 65536u]', {'x_load_dram': 1, 'iadd': 1}, C=1, iters=512, kind='mem',
         pre_iter='uint ib = gid + ((i & 3u) << 20);')
add_test('load_l2', '{a} + inb[ib + {u}u * 4096u]', {'load': 1, 'iadd': 1}, C=1, fit=True, iters=512, kind='mem',
         pre_iter='uint ib = (gid + i * 32u) & 0xfffu;')
add_test('load_bcast', '{a} + inb[ib + {u}u]', {'x_load_bcast': 1, 'iadd': 1}, C=1, iters=512, kind='mem',
         pre_iter='uint ib = (i & 255u) * 16u;')
add_test('load_shared', '{a} + sh[ib + {u}u * 128u]', {'x_load_shared': 1, 'iadd': 1}, C=1, fit=True, iters=512, kind='mem',
         pre=SH_PRE, pre_iter='uint ib = (lid + i) & 127u;')
add_test('load_shared_conflict', '{a} + sh[ib + {u}u]', {'x_load_shared_conflict': 1, 'iadd': 1}, C=1, iters=512, kind='mem',
         pre=SH_PRE, pre_iter='uint ib = (lid * 32u + i) & 4095u;')
add_test('store_dram', '{a} + k', {'x_store_dram': 1, 'iadd': 1}, C=1, iters=384, kind='mem',
         pre_iter='uint ob = gid + ((i & 3u) << 20);', post='outb[ob + {u}u * 65536u] = {a};')
add_test('store_l2', '{a} + k', {'store': 1, 'iadd': 1}, C=1, fit=True, iters=384, kind='mem',
         pre_iter='uint ob = (gid + i * 32u) & 0xfffu;', post='outb[ob + {u}u * 4096u] = {a};')
add_test('store_shared_live', '{a} + k', {'x_store_shared_live': 1, 'iadd': 1}, C=1, fit=True, iters=512, kind='mem',
         pre=SH_PRE, pre_iter='uint ib = (lid + i) & 127u;', post='sh[ib + {u}u * 128u] = {a};',
         post_loop='threadgroup_barrier(mem_flags::mem_threadgroup);\n'
                   '    for (uint q = 0u; q < 16u; q++) v0 ^= sh[((lid + q * 7u) & 127u) + q * 128u];',
         note='Reads back sh[] slices after loop so Metal AIR cannot DCE threadgroup stores')

add_test('atomic_global', '{a} + atomic_fetch_add_explicit(&((device atomic_uint *)outb)[ob + {u}u * 4096u], {a}, memory_order_relaxed)',
         {'atomic_global': 1, 'iadd': 1}, C=1, fit=True, iters=128, kind='mem',
         pre_iter='uint ob = (gid + i * 32u) & 0xfffu;')
add_test('atomic_global_dram', '{a} + atomic_fetch_add_explicit(&((device atomic_uint *)outb)[ob + {u}u * 65536u], {a}, memory_order_relaxed)',
         {'x_atomic_global_dram': 1, 'iadd': 1}, C=1, iters=128, kind='mem',
         pre_iter='uint ob = gid + ((i & 3u) << 20);')
add_test('atomic_shared', '{a} + atomic_fetch_add_explicit(&sha[ib + {u}u * 128u], {a}, memory_order_relaxed)',
         {'atomic_shared': 1, 'iadd': 1}, C=1, fit=True, iters=256, kind='mem',
         pre=SH_PRE_AT, pre_iter='uint ib = (lid + i) & 127u;')
add_test('barrier', '{a} + sh[(lid ^ 1u) + {u}u * 128u]',
         {'barrier': 2, 'x_store_shared_live': 1, 'x_load_shared': 1, 'iadd': 1}, C=1, fit=True, iters=192, kind='mem',
         pre=SH_PRE, prestep='sh[lid + {u}u * 128u] = {a}; threadgroup_barrier(mem_flags::mem_threadgroup);',
         poststep='threadgroup_barrier(mem_flags::mem_threadgroup);')
add_test('simdgroup_barrier', '{a} + sh[(lid ^ 1u) + {u}u * 128u]',
         {'x_sg_barrier': 2, 'x_store_shared_live': 1, 'x_load_shared': 1, 'iadd': 1}, C=1, iters=192, kind='mem',
         pre=SH_PRE, prestep='sh[lid + {u}u * 128u] = {a}; simdgroup_barrier(mem_flags::mem_threadgroup);',
         poststep='simdgroup_barrier(mem_flags::mem_threadgroup);')

# --- Branches ---
def arms(m, x='kf'):
    return ' '.join(['{a} = fma({a}, {a}, %s);' % x] * m)

for mm in (8, 32):
    add_test('branch_uniform_m%d' % mm, None, {'branch': 1, 'fmul': mm, 'logic': 1, 'cmp': 1},
             C=1, ty='float', fit=(mm == 32), iters=(128 if mm == 8 else 64), kind='branch',
             pre_iter='uint bi = i * 0x9e3779b9u + k, bd = bi ^ (gid * 0x9e3779b9u); (void)bd;',
             body='if ((bi & (1u << {u}u)) != 0u) {{ %s }} else {{ %s }}' % (arms(mm), arms(mm, 'kf2')))
    add_test('branch_divergent_m%d' % mm, None, {'branch': 1, 'diverge': 1, 'fmul': 2 * mm, 'logic': 1, 'cmp': 1},
             C=1, ty='float', fit=(mm == 32), iters=(128 if mm == 8 else 64), kind='branch',
             pre_iter='uint bi = i * 0x9e3779b9u + k, bd = bi ^ (gid * 0x9e3779b9u); (void)bi;',
             body='if ((bd & (1u << {u}u)) != 0u) {{ %s }} else {{ %s }}' % (arms(mm), arms(mm, 'kf2')))

# --- Native Apple Silicon classes (FP16, I16, SIMD-group, Matrix) ---
add_test('hadd', '{a} + {b}', {'x_hadd': 1}, ty='half', iters=1104)
add_test('hmul', '{a} * {b}', {'x_hmul': 1}, ty='half', iters=1104)
add_test('hfma', 'fma({a}, {b}, {c})', {'x_hfma': 1}, ty='half', iters=1104)
add_test('hdiv', 'half(0.5h) / ({a} + {b})', {'x_hdiv': 1}, ty='half', iters=276)
add_test('hsqrt', 'sqrt({a})', {'x_hsqrt': 1}, ty='half', iters=276)
add_test('hexp2', 'exp2({a})', {'x_hexp2': 1}, ty='half', iters=276)
add_test('u16_add', '{a} + {b}', {'x_u16add': 1}, ty='ushort', iters=1104)
add_test('u16_mul', '{a} * {b}', {'x_u16mul': 1}, ty='ushort', iters=552)
add_test('u16_mad', '{a} * {b} + {c}', {'x_u16mad': 1}, ty='ushort', iters=552)

add_test('simd_sum', 'simd_sum({a}) + {b}', {'x_sg_reduce': 1, 'iadd': 1}, iters=256)
add_test('simd_shuffle', 'simd_shuffle({a}, {b} & 31u) + {b}', {'x_shfl': 1, 'logic': 1, 'iadd': 1}, iters=256,
         note='Native Metal simd_shuffle (masked mod 32) vs SPIRV-Cross subgroupShuffle')
add_test('simd_shuffle_xor', 'simd_shuffle_xor({a}, 1u) + {b}', {'x_shfl_xor': 1, 'iadd': 1}, iters=552)
add_test('simd_broadcast', 'simd_broadcast({a}, 5u) + {b}', {'x_sg_bcast': 1, 'iadd': 1}, iters=552)
add_test('simd_ballot', 'uint(simd_vote::vote_t(simd_ballot(({a} & 1u) != 0u))) + {b}', {'x_ballot': 1, 'logic': 1, 'cmp': 1, 'iadd': 1}, iters=552)

# --- Dependent-chain latencies (1 simdgroup = 32 threads, A=32 vs 64) ---
LAT_SH_PRE = ('threadgroup uint sh[256];\n'
              '    for (uint q = lid; q < 256u; q += 32u) sh[q] = (q * 65u + 17u) & 255u;\n'
              '    threadgroup_barrier(mem_flags::mem_threadgroup);')

add_test('lat_fadd', '{a} + {b}', {'lat_fadd': 1}, ty='float', C=2, A=32, iters=4096, tg=32, threads=32, kind='lat',
         note='2-chain serial dependency ring, single 32-lane simdgroup')
add_test('lat_fmul', '{a} * {b}', {'lat_fmul': 1}, ty='float', C=2, A=32, iters=4096, tg=32, threads=32, kind='lat',
         note='2-chain serial dependency ring, single 32-lane simdgroup')
add_test('lat_ffma', 'fma({a}, kf2, kf)', {'lat_ffma': 1}, ty='float', C=1, A=32, iters=4096, tg=32, threads=32, kind='lat',
         note='1-chain nonlinear FMA latency, single 32-lane simdgroup')
add_test('lat_iadd', '{a} + {b}', {'lat_iadd': 1}, ty='uint', C=2, A=32, iters=4096, tg=32, threads=32, kind='lat',
         note='2-chain serial integer add latency, single 32-lane simdgroup')
add_test('lat_imul', '{a} * {b}', {'lat_imul': 1}, ty='uint', C=2, A=32, iters=4096, tg=32, threads=32, kind='lat',
         note='2-chain serial integer mul latency, single 32-lane simdgroup')
add_test('lat_fdiv', 'kf2 / ({a} + kf)', {'lat_fdiv': 1}, ty='float', C=1, A=32, iters=1024, tg=32, threads=32, kind='lat',
         note='1-chain reciprocal divide latency, single 32-lane simdgroup')
add_test('lat_fsqrt', 'sqrt({a} + kf)', {'lat_fsqrt': 1}, ty='float', C=1, A=32, iters=1024, tg=32, threads=32, kind='lat',
         note='1-chain sqrt latency, single 32-lane simdgroup')
add_test('lat_exp2', 'exp2({a} * kf2)', {'lat_exp2': 1}, ty='float', C=1, A=32, iters=1024, tg=32, threads=32, kind='lat',
         note='1-chain exp2 latency, single 32-lane simdgroup')
add_test('lat_hadd', '{a} + {b}', {'lat_hadd': 1}, ty='half', C=2, A=32, iters=4096, tg=32, threads=32, kind='lat',
         note='2-chain serial FP16 add latency, single 32-lane simdgroup')
add_test('lat_hfma', 'fma({a}, half(kf2), half(kf))', {'lat_hfma': 1}, ty='half', C=1, A=32, iters=4096, tg=32, threads=32, kind='lat',
         note='1-chain FP16 FMA latency, single 32-lane simdgroup')
add_test('lat_load_l1', 'inb[{a} & 255u]', {'lat_load_l1': 1}, ty='uint', C=1, A=32, iters=1024, tg=32, threads=32, kind='lat',
         note='1 KiB L1-resident pointer chase, single 32-lane simdgroup')
add_test('lat_load_shared', 'sh[{a} & 255u]', {'lat_load_shared': 1}, ty='uint', C=1, A=32, iters=1024, tg=32, threads=32, kind='lat',
         pre=LAT_SH_PRE, note='1 KiB threadgroup pointer chase (full 256-cycle), single 32-lane simdgroup')


def emit_variant(t, unroll):
    nm = '%s_%s' % (t['name'], 'a' if unroll == t['A'] else 'b')
    ctype, init_fmt, sink_fmt = TYPES[t['ty']]
    C = t['C']
    lines = []
    if t['pragma']:
        lines.append(t['pragma'])
    lines.append('kernel void %s(device const uint *inb [[buffer(0)]],' % nm)
    lines.append('               device uint *outb [[buffer(1)]],')
    lines.append('               constant PushConst &pc [[buffer(2)]],')
    lines.append('               uint gid [[thread_position_in_grid]],')
    lines.append('               uint lid [[thread_position_in_threadgroup]]) {')
    lines.append('    uint s = inb[gid & 0xfffffu] ^ pc.seed;')
    lines.append('    uint k = pc.k, k2 = pc.k2; int ki = int(pc.k); float kf = pc.kf, kf2 = pc.kf2;')
    lines.append('    (void)k; (void)k2; (void)ki; (void)kf; (void)kf2; (void)lid;')
    if t['pre']:
        lines.append('    ' + t['pre'])
    for j in range(C):
        lines.append('    %s v%d = %s;' % (ctype, j, init_fmt.format(i=j)))
    lines.append('    for (uint i = 0u; i < pc.iters; i++) {')
    if t['pre_iter']:
        lines.append('        ' + t['pre_iter'])
    for u in range(unroll):
        for j in range(C):
            a = 'v%d' % j
            b = 'v%d' % ((j + 1) % C)
            c = 'v%d' % ((j + 2) % C)
            d = 'v%d' % ((j + 3) % C)
            if t['prestep']:
                lines.append('        ' + t['prestep'].format(a=a, b=b, c=c, d=d, u=u, j=j))
            if t['body']:
                lines.append('        ' + t['body'].format(a=a, b=b, c=c, d=d, u=u, u4=u % 4, j=j))
            else:
                expr = t['step'].format(a=a, b=b, c=c, d=d, u=u, u4=u % 4, j=j)
                lines.append('        %s = %s;' % (a, expr))
            if t['post']:
                lines.append('        ' + t['post'].format(a=a, b=b, c=c, d=d, u=u, j=j))
            if t['poststep']:
                lines.append('        ' + t['poststep'].format(a=a, b=b, c=c, d=d, u=u, j=j))
    lines.append('    }')
    if t['post_loop']:
        lines.append('    ' + t['post_loop'])
    sink_expr = ' ^ '.join(sink_fmt.format(x='v%d' % j) for j in range(C))
    lines.append('    outb[0x3f0000u + (gid & 0xffffu)] = %s;' % sink_expr)
    lines.append('}\n')
    return '\n'.join(lines)


def emit_simdgroup_matrix_kernels():
    # Measure 8x8 simdgroup matrix multiply-accumulate (float and half)
    src = []
    for name, mtype, itype, unroll in [
        ('simdgroup_mm_f32_a', 'simdgroup_float8x8', 'float', 8),
        ('simdgroup_mm_f32_b', 'simdgroup_float8x8', 'float', 16),
        ('simdgroup_mm_f16_a', 'simdgroup_half8x8', 'half', 8),
        ('simdgroup_mm_f16_b', 'simdgroup_half8x8', 'half', 16),
    ]:
        src.append('kernel void %s(device const uint *inb [[buffer(0)]],' % name)
        src.append('               device uint *outb [[buffer(1)]],')
        src.append('               constant PushConst &pc [[buffer(2)]],')
        src.append('               uint gid [[thread_position_in_grid]],')
        src.append('               uint lid [[thread_position_in_threadgroup]],')
        src.append('               uint sid [[thread_index_in_simdgroup]]) {')
        src.append('    threadgroup %s tgbuf[128];' % itype)
        src.append('    uint s = inb[gid & 0xfffffu] ^ pc.seed;')
        src.append('    %s v = %s(1.0f + float(s & 63u) * 1e-4f);' % (itype, itype))
        src.append('    %s mb = %s(%s(pc.kf));' % (mtype, mtype, itype))
        src.append('    %s mc0 = %s(v * %s(0.5f));' % (mtype, mtype, itype))
        src.append('    %s mc1 = %s(v * %s(0.25f));' % (mtype, mtype, itype))
        src.append('    %s mc2 = %s(v * %s(0.125f));' % (mtype, mtype, itype))
        src.append('    %s mc3 = %s(v * %s(0.0625f));' % (mtype, mtype, itype))
        src.append('    for (uint i = 0u; i < pc.iters; i++) {')
        for u in range(unroll):
            idx = u % 4
            dst = 'mc%d' % idx
            a_src = 'mc%d' % ((idx + 1) % 4)
            src.append('        simdgroup_multiply_accumulate(%s, %s, mb, %s);' % (dst, a_src, dst))
        src.append('    }')
        src.append('    simdgroup_store(mc0, tgbuf, 8);')
        src.append('    simdgroup_barrier(mem_flags::mem_threadgroup);')
        src.append('    float f0 = float(tgbuf[sid & 63u]);')
        src.append('    simdgroup_store(mc1, tgbuf, 8);')
        src.append('    simdgroup_barrier(mem_flags::mem_threadgroup);')
        src.append('    f0 += float(tgbuf[sid & 63u]);')
        src.append('    simdgroup_store(mc2, tgbuf, 8);')
        src.append('    simdgroup_barrier(mem_flags::mem_threadgroup);')
        src.append('    f0 += float(tgbuf[sid & 63u]);')
        src.append('    simdgroup_store(mc3, tgbuf, 8);')
        src.append('    simdgroup_barrier(mem_flags::mem_threadgroup);')
        src.append('    f0 += float(tgbuf[sid & 63u]);')
        src.append('    outb[0x3f0000u + (gid & 0xffffu)] = as_type<uint>(f0);')
        src.append('}\n')
    return '\n'.join(src)


def main():
    parts = [HEADER]
    manifest = []
    for t in TESTS:
        parts.append(emit_variant(t, t['A']))
        parts.append(emit_variant(t, t['A'] * 2))
        manifest.append({
            'name': t['name'], 'a': t['name'] + '_a', 'b': t['name'] + '_b',
            'ops': t['ops'], 'fit': t['fit'], 'C': t['C'], 'A': t['A'],
            'iters': t['iters'], 'threads': t['threads'], 'tg': t['tg'], 'kind': t['kind'],
            'note': t['note'],
        })
    parts.append(emit_simdgroup_matrix_kernels())
    for mname, iters, ops in [
        ('simdgroup_mm_f32', 552, {'x_simd_mm_f32': 1}),
        ('simdgroup_mm_f16', 552, {'x_simd_mm_f16': 1}),
    ]:
        manifest.append({
            'name': mname, 'a': mname + '_a', 'b': mname + '_b',
            'ops': ops, 'fit': False, 'C': 1, 'A': 8,
            'iters': iters, 'threads': 65536, 'tg': 128, 'kind': 'alu',
            'note': '8x8 simdgroup_multiply_accumulate (1 op per unroll step across 32-lane simdgroup)',
        })

    metal_path = os.path.join(HERE, 'kernels.metal')
    air_path = os.path.join(HERE, 'kernels.air')
    lib_path = os.path.join(HERE, 'kernels.metallib')
    man_path = os.path.join(HERE, 'manifest.json')
    open(metal_path, 'w').write('\n'.join(parts))
    open(man_path, 'w').write(json.dumps(manifest, indent=1))

    print('Compiling', metal_path, '-> AIR -> metallib ...')
    subprocess.run(['xcrun', '-sdk', 'macosx', 'metal', '-O2', '-c', metal_path, '-o', air_path], check=True)
    subprocess.run(['xcrun', '-sdk', 'macosx', 'metallib', air_path, '-o', lib_path], check=True)
    print('Built', lib_path, '(', os.path.getsize(lib_path), 'bytes ), tests:', len(manifest))


if __name__ == '__main__':
    main()
