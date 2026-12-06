// SPDX-License-Identifier: GPL-3.0-or-later
// CUDA + Tensor Core (WMMA) microbenchmark for UCAS GPU cost-model calibration.
// Uses A-vs-2A unroll difference with 8-chain rings (throughput) and 1-warp
// serial chains with clock64() (latency), interleaved with fadd reference runs.
#include <cuda_runtime.h>
#include <cuda_fp16.h>
#include <mma.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

using namespace nvcuda;

#define NTHREADS (256 * 256)
#define BLOCK 256
#define GRID (NTHREADS / BLOCK)
#define ITERS 16
#define UNROLL_A 64
#define UNROLL_B 128

#define REP4(x) x x x x
#define REP16(x) REP4(REP4(x))
#define REP64(x) REP16(x)
#define REP128(x) REP16(x) REP16(x)

#define CUDA_CHECK(call) do { \
    cudaError_t err = (call); \
    if (err != cudaSuccess) { \
        fprintf(stderr, "CUDA error %s:%d: %s\n", __FILE__, __LINE__, cudaGetErrorString(err)); \
        exit(1); \
    } \
} while (0)

// --- Throughput kernel macro: 8-chain ring per thread ---
#define DEF_TP_F32(NAME, OP_EXPR) \
__global__ void tp_##NAME##_a(const float *in, float *out, int iters, float kf, float kf2) { \
    int gid = blockIdx.x * blockDim.x + threadIdx.x; \
    float r0 = in[gid], r1 = in[gid+1], r2 = in[gid+2], r3 = in[gid+3]; \
    float r4 = in[gid+4], r5 = in[gid+5], r6 = in[gid+6], r7 = in[gid+7]; \
    for (int i = 0; i < iters; i++) { \
        REP64( \
            r0 = (OP_EXPR(r0, r1, kf)); r1 = (OP_EXPR(r1, r2, kf)); \
            r2 = (OP_EXPR(r2, r3, kf)); r3 = (OP_EXPR(r3, r4, kf)); \
            r4 = (OP_EXPR(r4, r5, kf)); r5 = (OP_EXPR(r5, r6, kf)); \
            r6 = (OP_EXPR(r6, r7, kf)); r7 = (OP_EXPR(r7, r0, kf)); \
        ) \
    } \
    out[gid] = r0 + r1 + r2 + r3 + r4 + r5 + r6 + r7; \
} \
__global__ void tp_##NAME##_b(const float *in, float *out, int iters, float kf, float kf2) { \
    int gid = blockIdx.x * blockDim.x + threadIdx.x; \
    float r0 = in[gid], r1 = in[gid+1], r2 = in[gid+2], r3 = in[gid+3]; \
    float r4 = in[gid+4], r5 = in[gid+5], r6 = in[gid+6], r7 = in[gid+7]; \
    for (int i = 0; i < iters; i++) { \
        REP128( \
            r0 = (OP_EXPR(r0, r1, kf)); r1 = (OP_EXPR(r1, r2, kf)); \
            r2 = (OP_EXPR(r2, r3, kf)); r3 = (OP_EXPR(r3, r4, kf)); \
            r4 = (OP_EXPR(r4, r5, kf)); r5 = (OP_EXPR(r5, r6, kf)); \
            r6 = (OP_EXPR(r6, r7, kf)); r7 = (OP_EXPR(r7, r0, kf)); \
        ) \
    } \
    out[gid] = r0 + r1 + r2 + r3 + r4 + r5 + r6 + r7; \
}

#define OP_FADD(a, b, k) ((a) + (b))
#define OP_FMUL(a, b, k) ((a) * (b))
#define OP_FMA(a, b, k) fmaf((a), (b), (k))
#define OP_FDIV(a, b, k) ((a) / ((b) + (k)))
#define OP_FSQRT(a, b, k) sqrtf(fabsf(a) + (b) * 0.001f + 1.0f)
#define OP_FEXP2(a, b, k) exp2f(fminf(fmaxf((a), -4.0f), 4.0f) + (b) * 1e-6f)
#define OP_FLOG2(a, b, k) log2f(fabsf(a) + 1.0f + (b) * 1e-6f)
#define OP_FSIN(a, b, k) sinf((a) + (b) * 1e-3f)
#define OP_FPOW(a, b, k) powf(fabsf(a) + 1.1f, 0.5f + fabsf(b) * 1e-3f)
#define OP_FMIN(a, b, k) fminf((a), (b))

DEF_TP_F32(fadd, OP_FADD)
DEF_TP_F32(fmul, OP_FMUL)
DEF_TP_F32(fma, OP_FMA)
DEF_TP_F32(fdiv, OP_FDIV)
DEF_TP_F32(fsqrt, OP_FSQRT)
DEF_TP_F32(fexp2, OP_FEXP2)
DEF_TP_F32(flog2, OP_FLOG2)
DEF_TP_F32(fsin, OP_FSIN)
DEF_TP_F32(fpow, OP_FPOW)
DEF_TP_F32(fmin, OP_FMIN)

// --- Integer throughput kernels ---
#define DEF_TP_U32(NAME, OP_EXPR) \
__global__ void tp_##NAME##_a(const uint32_t *in, uint32_t *out, int iters, uint32_t k, uint32_t k2) { \
    int gid = blockIdx.x * blockDim.x + threadIdx.x; \
    uint32_t r0 = in[gid], r1 = in[gid+1], r2 = in[gid+2], r3 = in[gid+3]; \
    uint32_t r4 = in[gid+4], r5 = in[gid+5], r6 = in[gid+6], r7 = in[gid+7]; \
    for (int i = 0; i < iters; i++) { \
        REP64( \
            r0 = (OP_EXPR(r0, r1, k, k2)); r1 = (OP_EXPR(r1, r2, k, k2)); \
            r2 = (OP_EXPR(r2, r3, k, k2)); r3 = (OP_EXPR(r3, r4, k, k2)); \
            r4 = (OP_EXPR(r4, r5, k, k2)); r5 = (OP_EXPR(r5, r6, k, k2)); \
            r6 = (OP_EXPR(r6, r7, k, k2)); r7 = (OP_EXPR(r7, r0, k, k2)); \
        ) \
    } \
    out[gid] = r0 ^ r1 ^ r2 ^ r3 ^ r4 ^ r5 ^ r6 ^ r7; \
} \
__global__ void tp_##NAME##_b(const uint32_t *in, uint32_t *out, int iters, uint32_t k, uint32_t k2) { \
    int gid = blockIdx.x * blockDim.x + threadIdx.x; \
    uint32_t r0 = in[gid], r1 = in[gid+1], r2 = in[gid+2], r3 = in[gid+3]; \
    uint32_t r4 = in[gid+4], r5 = in[gid+5], r6 = in[gid+6], r7 = in[gid+7]; \
    for (int i = 0; i < iters; i++) { \
        REP128( \
            r0 = (OP_EXPR(r0, r1, k, k2)); r1 = (OP_EXPR(r1, r2, k, k2)); \
            r2 = (OP_EXPR(r2, r3, k, k2)); r3 = (OP_EXPR(r3, r4, k, k2)); \
            r4 = (OP_EXPR(r4, r5, k, k2)); r5 = (OP_EXPR(r5, r6, k, k2)); \
            r6 = (OP_EXPR(r6, r7, k, k2)); r7 = (OP_EXPR(r7, r0, k, k2)); \
        ) \
    } \
    out[gid] = r0 ^ r1 ^ r2 ^ r3 ^ r4 ^ r5 ^ r6 ^ r7; \
}

#define OP_IADD(a, b, k, k2) ((a) + (b))
#define OP_LOGIC(a, b, k, k2) ((a) ^ (b))
#define OP_SHIFT(a, b, k, k2) ((a) ^ ((b) << ((k2) & 15)))
#define OP_IMUL(a, b, k, k2) ((a) * (b))
#define OP_IDIV(a, b, k, k2) ((a) / ((b) | 1u))
#define OP_IDIVK(a, b, k, k2) (((a) ^ (b)) / 7u)
#define OP_BITCNT(a, b, k, k2) (__popc((a) ^ (b)))
#define OP_SELECT(a, b, k, k2) (((a) < (b)) ? (a) : (b))
#define OP_DP4A(a, b, k, k2) ((uint32_t)__dp4a((int)(a), (int)(b), (int)(k)))

DEF_TP_U32(iadd, OP_IADD)
DEF_TP_U32(logic, OP_LOGIC)
DEF_TP_U32(shift, OP_SHIFT)
DEF_TP_U32(imul, OP_IMUL)
DEF_TP_U32(idiv, OP_IDIV)
DEF_TP_U32(idivk, OP_IDIVK)
DEF_TP_U32(bitcnt, OP_BITCNT)
DEF_TP_U32(select, OP_SELECT)
DEF_TP_U32(dp4a, OP_DP4A)

// --- FP64 throughput ---
#define DEF_TP_F64(NAME, OP_EXPR) \
__global__ void tp_##NAME##_a(const double *in, double *out, int iters, double kf) { \
    int gid = blockIdx.x * blockDim.x + threadIdx.x; \
    double r0 = in[gid], r1 = in[gid+1], r2 = in[gid+2], r3 = in[gid+3]; \
    double r4 = in[gid+4], r5 = in[gid+5], r6 = in[gid+6], r7 = in[gid+7]; \
    for (int i = 0; i < iters; i++) { \
        REP64( \
            r0 = (OP_EXPR(r0, r1, kf)); r1 = (OP_EXPR(r1, r2, kf)); \
            r2 = (OP_EXPR(r2, r3, kf)); r3 = (OP_EXPR(r3, r4, kf)); \
            r4 = (OP_EXPR(r4, r5, kf)); r5 = (OP_EXPR(r5, r6, kf)); \
            r6 = (OP_EXPR(r6, r7, kf)); r7 = (OP_EXPR(r7, r0, kf)); \
        ) \
    } \
    out[gid] = r0 + r1 + r2 + r3 + r4 + r5 + r6 + r7; \
} \
__global__ void tp_##NAME##_b(const double *in, double *out, int iters, double kf) { \
    int gid = blockIdx.x * blockDim.x + threadIdx.x; \
    double r0 = in[gid], r1 = in[gid+1], r2 = in[gid+2], r3 = in[gid+3]; \
    double r4 = in[gid+4], r5 = in[gid+5], r6 = in[gid+6], r7 = in[gid+7]; \
    for (int i = 0; i < iters; i++) { \
        REP128( \
            r0 = (OP_EXPR(r0, r1, kf)); r1 = (OP_EXPR(r1, r2, kf)); \
            r2 = (OP_EXPR(r2, r3, kf)); r3 = (OP_EXPR(r3, r4, kf)); \
            r4 = (OP_EXPR(r4, r5, kf)); r5 = (OP_EXPR(r5, r6, kf)); \
            r6 = (OP_EXPR(r6, r7, kf)); r7 = (OP_EXPR(r7, r0, kf)); \
        ) \
    } \
    out[gid] = r0 + r1 + r2 + r3 + r4 + r5 + r6 + r7; \
}

#define OP_DADD(a, b, k) ((a) + (b))
#define OP_DFMA(a, b, k) fma((a), (b), (k))
DEF_TP_F64(f64_add, OP_DADD)
DEF_TP_F64(f64_fma, OP_DFMA)

// --- FP16x2 throughput ---
__global__ void tp_hfma2_a(const __half2 *in, __half2 *out, int iters, __half2 k) {
    int gid = blockIdx.x * blockDim.x + threadIdx.x;
    __half2 r0 = in[gid], r1 = in[gid+1], r2 = in[gid+2], r3 = in[gid+3];
    __half2 r4 = in[gid+4], r5 = in[gid+5], r6 = in[gid+6], r7 = in[gid+7];
    for (int i = 0; i < iters; i++) {
        REP64(
            r0 = __hfma2(r0, r1, k); r1 = __hfma2(r1, r2, k);
            r2 = __hfma2(r2, r3, k); r3 = __hfma2(r3, r4, k);
            r4 = __hfma2(r4, r5, k); r5 = __hfma2(r5, r6, k);
            r6 = __hfma2(r6, r7, k); r7 = __hfma2(r7, r0, k);
        )
    }
    out[gid] = __hadd2(__hadd2(r0, r1), __hadd2(r2, r3));
}
__global__ void tp_hfma2_b(const __half2 *in, __half2 *out, int iters, __half2 k) {
    int gid = blockIdx.x * blockDim.x + threadIdx.x;
    __half2 r0 = in[gid], r1 = in[gid+1], r2 = in[gid+2], r3 = in[gid+3];
    __half2 r4 = in[gid+4], r5 = in[gid+5], r6 = in[gid+6], r7 = in[gid+7];
    for (int i = 0; i < iters; i++) {
        REP128(
            r0 = __hfma2(r0, r1, k); r1 = __hfma2(r1, r2, k);
            r2 = __hfma2(r2, r3, k); r3 = __hfma2(r3, r4, k);
            r4 = __hfma2(r4, r5, k); r5 = __hfma2(r5, r6, k);
            r6 = __hfma2(r6, r7, k); r7 = __hfma2(r7, r0, k);
        )
    }
    out[gid] = __hadd2(__hadd2(r0, r1), __hadd2(r2, r3));
}

// --- Shared memory load & barrier throughput ---
__global__ void tp_shared_load_a(const uint32_t *in, uint32_t *out, int iters) {
    __shared__ uint32_t smem[256];
    int tid = threadIdx.x;
    smem[tid] = in[blockIdx.x * blockDim.x + tid];
    __syncthreads();
    uint32_t acc = tid;
    for (int i = 0; i < iters; i++) {
        REP64(acc ^= smem[(acc + tid) & 255];)
    }
    out[blockIdx.x * blockDim.x + tid] = acc;
}
__global__ void tp_shared_load_b(const uint32_t *in, uint32_t *out, int iters) {
    __shared__ uint32_t smem[256];
    int tid = threadIdx.x;
    smem[tid] = in[blockIdx.x * blockDim.x + tid];
    __syncthreads();
    uint32_t acc = tid;
    for (int i = 0; i < iters; i++) {
        REP128(acc ^= smem[(acc + tid) & 255];)
    }
    out[blockIdx.x * blockDim.x + tid] = acc;
}

__global__ void tp_barrier_a(uint32_t *out, int iters) {
    int tid = threadIdx.x;
    for (int i = 0; i < iters; i++) {
        REP64(__syncthreads();)
    }
    if (tid == 0) out[blockIdx.x] = iters;
}
__global__ void tp_barrier_b(uint32_t *out, int iters) {
    int tid = threadIdx.x;
    for (int i = 0; i < iters; i++) {
        REP128(__syncthreads();)
    }
    if (tid == 0) out[blockIdx.x] = iters;
}

// --- Tensor Core (WMMA) m16n16k16 f16->f32 throughput (8 independent accumulators per warp) ---
__global__ void tp_wmma_f16_f32_a(const half *A, const half *B, float *C, int iters) {
    wmma::fragment<wmma::matrix_a, 16, 16, 16, half, wmma::row_major> a_frag;
    wmma::fragment<wmma::matrix_b, 16, 16, 16, half, wmma::col_major> b_frag;
    wmma::fragment<wmma::accumulator, 16, 16, 16, float> c0, c1, c2, c3, c4, c5, c6, c7;
    wmma::load_matrix_sync(a_frag, A, 16);
    wmma::load_matrix_sync(b_frag, B, 16);
    wmma::fill_fragment(c0, 0.0f); wmma::fill_fragment(c1, 0.0f);
    wmma::fill_fragment(c2, 0.0f); wmma::fill_fragment(c3, 0.0f);
    wmma::fill_fragment(c4, 0.0f); wmma::fill_fragment(c5, 0.0f);
    wmma::fill_fragment(c6, 0.0f); wmma::fill_fragment(c7, 0.0f);
    for (int i = 0; i < iters; i++) {
        REP16(
            wmma::mma_sync(c0, a_frag, b_frag, c0);
            wmma::mma_sync(c1, a_frag, b_frag, c1);
            wmma::mma_sync(c2, a_frag, b_frag, c2);
            wmma::mma_sync(c3, a_frag, b_frag, c3);
            wmma::mma_sync(c4, a_frag, b_frag, c4);
            wmma::mma_sync(c5, a_frag, b_frag, c5);
            wmma::mma_sync(c6, a_frag, b_frag, c6);
            wmma::mma_sync(c7, a_frag, b_frag, c7);
        )
    }
    for (int t = 0; t < c0.num_elements; t++) c0.x[t] += c1.x[t] + c2.x[t] + c3.x[t] + c4.x[t] + c5.x[t] + c6.x[t] + c7.x[t];
    if (threadIdx.x < 32 && blockIdx.x == 0) wmma::store_matrix_sync(C, c0, 16, wmma::mem_row_major);
}
__global__ void tp_wmma_f16_f32_b(const half *A, const half *B, float *C, int iters) {
    wmma::fragment<wmma::matrix_a, 16, 16, 16, half, wmma::row_major> a_frag;
    wmma::fragment<wmma::matrix_b, 16, 16, 16, half, wmma::col_major> b_frag;
    wmma::fragment<wmma::accumulator, 16, 16, 16, float> c0, c1, c2, c3, c4, c5, c6, c7;
    wmma::load_matrix_sync(a_frag, A, 16);
    wmma::load_matrix_sync(b_frag, B, 16);
    wmma::fill_fragment(c0, 0.0f); wmma::fill_fragment(c1, 0.0f);
    wmma::fill_fragment(c2, 0.0f); wmma::fill_fragment(c3, 0.0f);
    wmma::fill_fragment(c4, 0.0f); wmma::fill_fragment(c5, 0.0f);
    wmma::fill_fragment(c6, 0.0f); wmma::fill_fragment(c7, 0.0f);
    for (int i = 0; i < iters; i++) {
        REP16(
            wmma::mma_sync(c0, a_frag, b_frag, c0);
            wmma::mma_sync(c1, a_frag, b_frag, c1);
            wmma::mma_sync(c2, a_frag, b_frag, c2);
            wmma::mma_sync(c3, a_frag, b_frag, c3);
            wmma::mma_sync(c4, a_frag, b_frag, c4);
            wmma::mma_sync(c5, a_frag, b_frag, c5);
            wmma::mma_sync(c6, a_frag, b_frag, c6);
            wmma::mma_sync(c7, a_frag, b_frag, c7);
        )
        REP16(
            wmma::mma_sync(c0, a_frag, b_frag, c0);
            wmma::mma_sync(c1, a_frag, b_frag, c1);
            wmma::mma_sync(c2, a_frag, b_frag, c2);
            wmma::mma_sync(c3, a_frag, b_frag, c3);
            wmma::mma_sync(c4, a_frag, b_frag, c4);
            wmma::mma_sync(c5, a_frag, b_frag, c5);
            wmma::mma_sync(c6, a_frag, b_frag, c6);
            wmma::mma_sync(c7, a_frag, b_frag, c7);
        )
    }
    for (int t = 0; t < c0.num_elements; t++) c0.x[t] += c1.x[t] + c2.x[t] + c3.x[t] + c4.x[t] + c5.x[t] + c6.x[t] + c7.x[t];
    if (threadIdx.x < 32 && blockIdx.x == 0) wmma::store_matrix_sync(C, c0, 16, wmma::mem_row_major);
}

// --- Latency kernels (1 warp, 1 serial chain, clock64()) ---
#define DEF_LAT_F32(NAME, EXPR) \
__global__ void lat_##NAME(float seed, float kf, float *out, uint64_t *clk_out, int steps) { \
    float a = seed; \
    uint64_t t0 = clock64(); \
    for (int i = 0; i < steps; i++) { \
        REP16(a = (EXPR);) \
    } \
    uint64_t t1 = clock64(); \
    if (threadIdx.x == 0) { *out = a; *clk_out = t1 - t0; } \
}

DEF_LAT_F32(fadd, a + kf)
DEF_LAT_F32(fma, fmaf(a, kf, 0.5f))
DEF_LAT_F32(fdiv, kf / (fabsf(a) + 1.0f))
DEF_LAT_F32(fsqrt, sqrtf(fabsf(a) + 1.0f))
DEF_LAT_F32(fexp2, exp2f(fminf(fmaxf(a, -4.0f), 4.0f)))

__global__ void lat_iadd(uint32_t seed, uint32_t k, uint32_t *out, uint64_t *clk_out, int steps) {
    uint32_t a = seed;
    uint64_t t0 = clock64();
    for (int i = 0; i < steps; i++) { REP16(a = a + k;) }
    uint64_t t1 = clock64();
    if (threadIdx.x == 0) { *out = a; *clk_out = t1 - t0; }
}
__global__ void lat_imul(uint32_t seed, uint32_t k, uint32_t *out, uint64_t *clk_out, int steps) {
    uint32_t a = seed;
    uint64_t t0 = clock64();
    for (int i = 0; i < steps; i++) { REP16(a = a * k;) }
    uint64_t t1 = clock64();
    if (threadIdx.x == 0) { *out = a; *clk_out = t1 - t0; }
}
__global__ void lat_wmma(const half *A, const half *B, float *C, uint64_t *clk_out, int steps) {
    wmma::fragment<wmma::matrix_a, 16, 16, 16, half, wmma::row_major> a_frag;
    wmma::fragment<wmma::matrix_b, 16, 16, 16, half, wmma::col_major> b_frag;
    wmma::fragment<wmma::accumulator, 16, 16, 16, float> c_frag;
    wmma::load_matrix_sync(a_frag, A, 16);
    wmma::load_matrix_sync(b_frag, B, 16);
    wmma::fill_fragment(c_frag, 0.0f);
    __syncwarp();
    uint64_t t0 = clock64();
    for (int i = 0; i < steps; i++) {
        REP16(wmma::mma_sync(c_frag, a_frag, b_frag, c_frag);)
    }
    __syncwarp();
    uint64_t t1 = clock64();
    if (threadIdx.x == 0) *clk_out = t1 - t0;
    wmma::store_matrix_sync(C, c_frag, 16, wmma::mem_row_major);
}

static int cmp_double(const void *a, const void *b) {
    double da = *(const double *)a, db = *(const double *)b;
    return (da > db) - (da < db);
}

static double median(double *arr, int n) {
    qsort(arr, n, sizeof(double), cmp_double);
    return (n % 2) ? arr[n / 2] : 0.5 * (arr[n / 2 - 1] + arr[n / 2]);
}

template <typename F>
static double time_ms(F launch) {
    cudaEvent_t s, e;
    CUDA_CHECK(cudaEventCreate(&s));
    CUDA_CHECK(cudaEventCreate(&e));
    CUDA_CHECK(cudaEventRecord(s));
    launch();
    CUDA_CHECK(cudaEventRecord(e));
    CUDA_CHECK(cudaEventSynchronize(e));
    float ms = 0.0f;
    CUDA_CHECK(cudaEventElapsedTime(&ms, s, e));
    CUDA_CHECK(cudaEventDestroy(s));
    CUDA_CHECK(cudaEventDestroy(e));
    return (double)ms;
}

template <typename FA, typename FB, typename XA, typename XB>
static void bench_tp(const char *name, FA fa, FB fb, XA xa, XB xb, double scale_ops, int runs) {
    double *ratios = (double *)malloc(runs * sizeof(double));
    double *fadd_ns = (double *)malloc(runs * sizeof(double));
    double *x_ns = (double *)malloc(runs * sizeof(double));
    // warmup
    fa(); fb(); xa(); xb();
    CUDA_CHECK(cudaDeviceSynchronize());
    for (int r = 0; r < runs; r++) {
        double tfa = time_ms(fa);
        double tfb = time_ms(fb);
        double txa = time_ms(xa);
        double txb = time_ms(xb);
        double df = tfb - tfa;
        double dx = txb - txa;
        fadd_ns[r] = df * 1e6;
        x_ns[r] = dx * 1e6;
        ratios[r] = (df > 0.0) ? (dx / df) * scale_ops : 0.0;
    }
    printf("TP %-16s ratio=%.4f (min=%.4f max=%.4f) df_ms=%.4f dx_ms=%.4f\n",
           name, median(ratios, runs), ratios[0], ratios[runs - 1],
           median(fadd_ns, runs) / 1e6, median(x_ns, runs) / 1e6);
    fflush(stdout);
    free(ratios); free(fadd_ns); free(x_ns);
}

int main(void) {
    cudaDeviceProp prop;
    CUDA_CHECK(cudaGetDeviceProperties(&prop, 0));
    int clock_khz = 0, mem_clock_khz = 0;
    cudaDeviceGetAttribute(&clock_khz, cudaDevAttrClockRate, 0);
    cudaDeviceGetAttribute(&mem_clock_khz, cudaDevAttrMemoryClockRate, 0);
    printf("DEVICE: %s cc=%d.%d SMs=%d warp=%d clock_kHz=%d mem_clock_kHz=%d bus_bits=%d l2=%d smem_per_sm=%zu\n",
           prop.name, prop.major, prop.minor, prop.multiProcessorCount, prop.warpSize,
           clock_khz, mem_clock_khz, prop.memoryBusWidth, prop.l2CacheSize, prop.sharedMemPerMultiprocessor);

    float *d_fin, *d_fout, *d_C;
    uint32_t *d_uin, *d_uout;
    double *d_din, *d_dout;
    __half2 *d_hin, *d_hout;
    half *d_A, *d_B;
    uint64_t *d_clk;

    CUDA_CHECK(cudaMalloc(&d_fin, (NTHREADS + 16) * sizeof(float)));
    CUDA_CHECK(cudaMalloc(&d_fout, NTHREADS * sizeof(float)));
    CUDA_CHECK(cudaMalloc(&d_uin, (NTHREADS + 16) * sizeof(uint32_t)));
    CUDA_CHECK(cudaMalloc(&d_uout, NTHREADS * sizeof(uint32_t)));
    CUDA_CHECK(cudaMalloc(&d_din, (NTHREADS + 16) * sizeof(double)));
    CUDA_CHECK(cudaMalloc(&d_dout, NTHREADS * sizeof(double)));
    CUDA_CHECK(cudaMalloc(&d_hin, (NTHREADS + 16) * sizeof(__half2)));
    CUDA_CHECK(cudaMalloc(&d_hout, NTHREADS * sizeof(__half2)));
    CUDA_CHECK(cudaMalloc(&d_A, 256 * sizeof(half)));
    CUDA_CHECK(cudaMalloc(&d_B, 256 * sizeof(half)));
    CUDA_CHECK(cudaMalloc(&d_C, 256 * sizeof(float)));
    CUDA_CHECK(cudaMalloc(&d_clk, sizeof(uint64_t)));

    float *h_f = (float *)malloc((NTHREADS + 16) * sizeof(float));
    uint32_t *h_u = (uint32_t *)malloc((NTHREADS + 16) * sizeof(uint32_t));
    double *h_d = (double *)malloc((NTHREADS + 16) * sizeof(double));
    __half2 *h_h = (__half2 *)malloc((NTHREADS + 16) * sizeof(__half2));
    for (int i = 0; i < NTHREADS + 16; i++) {
        h_u[i] = (uint32_t)(i * 2654435761u + 1234567u);
        h_f[i] = 1.0f + (float)(h_u[i] & 255) * 0.003f;
        h_d[i] = (double)h_f[i];
        h_h[i] = __float2half2_rn(h_f[i]);
    }
    CUDA_CHECK(cudaMemcpy(d_fin, h_f, (NTHREADS + 16) * sizeof(float), cudaMemcpyHostToDevice));
    CUDA_CHECK(cudaMemcpy(d_uin, h_u, (NTHREADS + 16) * sizeof(uint32_t), cudaMemcpyHostToDevice));
    CUDA_CHECK(cudaMemcpy(d_din, h_d, (NTHREADS + 16) * sizeof(double), cudaMemcpyHostToDevice));
    CUDA_CHECK(cudaMemcpy(d_hin, h_h, (NTHREADS + 16) * sizeof(__half2), cudaMemcpyHostToDevice));
    CUDA_CHECK(cudaMemset(d_A, 0x3c, 256 * sizeof(half)));
    CUDA_CHECK(cudaMemset(d_B, 0x3c, 256 * sizeof(half)));

    const int runs = 11;
    const float kf = 1.0000001f, kf2 = 0.5f;
    const uint32_t ku = 2654435769u, ku2 = 5u;
    const __half2 kh = __float2half2_rn(1.0005f);

    auto fa = [&]() { tp_fadd_a<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS, kf, kf2); };
    auto fb = [&]() { tp_fadd_b<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS, kf, kf2); };

    bench_tp("fadd", fa, fb, fa, fb, 1.0, runs);
    bench_tp("fmul", fa, fb, [&]() { tp_fmul_a<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS, kf, kf2); }, [&]() { tp_fmul_b<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS, kf, kf2); }, 1.0, runs);
    bench_tp("fma", fa, fb, [&]() { tp_fma_a<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS, kf, kf2); }, [&]() { tp_fma_b<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS, kf, kf2); }, 1.0, runs);
    bench_tp("fdiv", fa, fb, [&]() { tp_fdiv_a<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/4, kf, kf2); }, [&]() { tp_fdiv_b<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/4, kf, kf2); }, 4.0, runs);
    bench_tp("fsqrt", fa, fb, [&]() { tp_fsqrt_a<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/4, kf, kf2); }, [&]() { tp_fsqrt_b<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/4, kf, kf2); }, 4.0, runs);
    bench_tp("fexp2", fa, fb, [&]() { tp_fexp2_a<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/4, kf, kf2); }, [&]() { tp_fexp2_b<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/4, kf, kf2); }, 4.0, runs);
    bench_tp("flog2", fa, fb, [&]() { tp_flog2_a<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/4, kf, kf2); }, [&]() { tp_flog2_b<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/4, kf, kf2); }, 4.0, runs);
    bench_tp("fsin", fa, fb, [&]() { tp_fsin_a<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/4, kf, kf2); }, [&]() { tp_fsin_b<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/4, kf, kf2); }, 4.0, runs);
    bench_tp("fpow", fa, fb, [&]() { tp_fpow_a<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/8, kf, kf2); }, [&]() { tp_fpow_b<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS/8, kf, kf2); }, 8.0, runs);
    bench_tp("fmin", fa, fb, [&]() { tp_fmin_a<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS, kf, kf2); }, [&]() { tp_fmin_b<<<GRID, BLOCK>>>(d_fin, d_fout, ITERS, kf, kf2); }, 1.0, runs);

    bench_tp("iadd", fa, fb, [&]() { tp_iadd_a<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, [&]() { tp_iadd_b<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, 1.0, runs);
    bench_tp("logic", fa, fb, [&]() { tp_logic_a<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, [&]() { tp_logic_b<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, 1.0, runs);
    bench_tp("shift", fa, fb, [&]() { tp_shift_a<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, [&]() { tp_shift_b<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, 1.0, runs);
    bench_tp("imul", fa, fb, [&]() { tp_imul_a<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, [&]() { tp_imul_b<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, 1.0, runs);
    bench_tp("idiv", fa, fb, [&]() { tp_idiv_a<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS/8, ku, ku2); }, [&]() { tp_idiv_b<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS/8, ku, ku2); }, 8.0, runs);
    bench_tp("idivk", fa, fb, [&]() { tp_idivk_a<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS/4, ku, ku2); }, [&]() { tp_idivk_b<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS/4, ku, ku2); }, 4.0, runs);
    bench_tp("bitcnt", fa, fb, [&]() { tp_bitcnt_a<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, [&]() { tp_bitcnt_b<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, 1.0, runs);
    bench_tp("select", fa, fb, [&]() { tp_select_a<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, [&]() { tp_select_b<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, 1.0, runs);
    bench_tp("dp4a", fa, fb, [&]() { tp_dp4a_a<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, [&]() { tp_dp4a_b<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS, ku, ku2); }, 1.0, runs);

    bench_tp("f64_add", fa, fb, [&]() { tp_f64_add_a<<<GRID, BLOCK>>>(d_din, d_dout, ITERS/8, 1.0000001); }, [&]() { tp_f64_add_b<<<GRID, BLOCK>>>(d_din, d_dout, ITERS/8, 1.0000001); }, 8.0, runs);
    bench_tp("f64_fma", fa, fb, [&]() { tp_f64_fma_a<<<GRID, BLOCK>>>(d_din, d_dout, ITERS/8, 1.0000001); }, [&]() { tp_f64_fma_b<<<GRID, BLOCK>>>(d_din, d_dout, ITERS/8, 1.0000001); }, 8.0, runs);
    bench_tp("hfma2", fa, fb, [&]() { tp_hfma2_a<<<GRID, BLOCK>>>(d_hin, d_hout, ITERS, kh); }, [&]() { tp_hfma2_b<<<GRID, BLOCK>>>(d_hin, d_hout, ITERS, kh); }, 1.0, runs);

    // shared_load & barrier: 1 chain per thread (8x fewer ops/iter than 8-chain ring)
    bench_tp("shared_load", fa, fb, [&]() { tp_shared_load_a<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS); }, [&]() { tp_shared_load_b<<<GRID, BLOCK>>>(d_uin, d_uout, ITERS); }, 8.0, runs);
    bench_tp("barrier_256", fa, fb, [&]() { tp_barrier_a<<<GRID, BLOCK>>>(d_uout, ITERS); }, [&]() { tp_barrier_b<<<GRID, BLOCK>>>(d_uout, ITERS); }, 8.0, runs);

    // WMMA m16n16k16: 16*8 = 128 mma_sync ops per iter vs 16*8 = 128 fadd ops per iter -> scale = 1.0
    bench_tp("wmma_f16_f32", fa, fb, [&]() { tp_wmma_f16_f32_a<<<GRID, BLOCK>>>(d_A, d_B, d_C, ITERS); }, [&]() { tp_wmma_f16_f32_b<<<GRID, BLOCK>>>(d_A, d_B, d_C, ITERS); }, 1.0, runs);

    // --- Latency (SM cycles per op, A vs 2A with 1 warp) ---
    uint64_t c1 = 0, c2 = 0;
    auto run_lat = [&](const char *name, auto fn) {
        fn(64); CUDA_CHECK(cudaMemcpy(&c1, d_clk, sizeof(uint64_t), cudaMemcpyDeviceToHost));
        fn(128); CUDA_CHECK(cudaMemcpy(&c2, d_clk, sizeof(uint64_t), cudaMemcpyDeviceToHost));
        printf("LAT %-16s cycles=%.2f\n", name, (double)(c2 - c1) / (64.0 * 16.0));
    };
    run_lat("fadd", [&](int s) { lat_fadd<<<1, 32>>>(1.23f, kf, d_fout, d_clk, s); });
    run_lat("fma", [&](int s) { lat_fma<<<1, 32>>>(1.23f, kf, d_fout, d_clk, s); });
    run_lat("fdiv", [&](int s) { lat_fdiv<<<1, 32>>>(1.23f, kf, d_fout, d_clk, s); });
    run_lat("fsqrt", [&](int s) { lat_fsqrt<<<1, 32>>>(1.23f, kf, d_fout, d_clk, s); });
    run_lat("fexp2", [&](int s) { lat_fexp2<<<1, 32>>>(1.23f, kf, d_fout, d_clk, s); });
    run_lat("iadd", [&](int s) { lat_iadd<<<1, 32>>>(123u, ku, d_uout, d_clk, s); });
    run_lat("imul", [&](int s) { lat_imul<<<1, 32>>>(123u, ku, d_uout, d_clk, s); });
    run_lat("wmma_f16_f32", [&](int s) { lat_wmma<<<1, 32>>>(d_A, d_B, d_C, d_clk, s); });

    free(h_f); free(h_u); free(h_d); free(h_h);
    return 0;
}
