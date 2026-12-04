// SPDX-License-Identifier: GPL-3.0-or-later
// Standalone Apple Silicon Metal / AIR microbenchmark runner (MRC: -fno-objc-arc).
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <dispatch/dispatch.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef struct {
    uint32_t iters;
    uint32_t seed;
    uint32_t k;
    uint32_t k2;
    float kf;
    float kf2;
    uint32_t pad0;
    uint32_t pad1;
} PushConst;

static uint64_t monotonic_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC_RAW, &ts);
    return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

static int cmp_double(const void *a, const void *b) {
    double da = *(const double *)a;
    double db = *(const double *)b;
    return (da > db) - (da < db);
}

static double percentile_sorted(const double *s, int n, double p) {
    if (n <= 0) return 0.0;
    if (n == 1) return s[0];
    double idx = p * (double)(n - 1);
    int lo = (int)floor(idx);
    int hi = (int)ceil(idx);
    double f = idx - (double)lo;
    return s[lo] * (1.0 - f) + s[hi] * f;
}

typedef struct {
    int n_raw;
    int n_kept;
    int rejected;
    double median;
    double median_lo;
    double median_hi;
    double mean;
    double stddev;
    double cv;
    double min;
    double p25;
    double p75;
    double p95;
    double max;
} Stats;

static Stats compute_stats(const double *samples, int n, uint32_t seed) {
    Stats st;
    memset(&st, 0, sizeof(st));
    st.n_raw = n;
    if (n <= 0) return st;

    double *sorted = (double *)malloc((size_t)n * sizeof(double));
    memcpy(sorted, samples, (size_t)n * sizeof(double));
    qsort(sorted, (size_t)n, sizeof(double), cmp_double);

    double q1 = percentile_sorted(sorted, n, 0.25);
    double q3 = percentile_sorted(sorted, n, 0.75);
    double iqr = q3 - q1;
    double lo_fence = q1 - 1.5 * iqr;
    double hi_fence = q3 + 1.5 * iqr;

    double *kept = (double *)malloc((size_t)n * sizeof(double));
    int nk = 0;
    for (int i = 0; i < n; i++) {
        if (sorted[i] >= lo_fence && sorted[i] <= hi_fence) {
            kept[nk++] = sorted[i];
        }
    }
    if (nk < 3) {
        memcpy(kept, sorted, (size_t)n * sizeof(double));
        nk = n;
    }

    st.n_kept = nk;
    st.rejected = n - nk;
    st.median = percentile_sorted(kept, nk, 0.5);
    st.min = kept[0];
    st.p25 = percentile_sorted(kept, nk, 0.25);
    st.p75 = percentile_sorted(kept, nk, 0.75);
    st.p95 = percentile_sorted(kept, nk, 0.95);
    st.max = kept[nk - 1];

    double sum = 0.0;
    for (int i = 0; i < nk; i++) sum += kept[i];
    st.mean = sum / (double)nk;

    double var = 0.0;
    for (int i = 0; i < nk; i++) {
        double d = kept[i] - st.mean;
        var += d * d;
    }
    st.stddev = (nk > 1) ? sqrt(var / (double)(nk - 1)) : 0.0;
    st.cv = (st.mean > 0.0) ? (st.stddev / st.mean) : 0.0;

    // Bootstrap 95% CI for median (1000 resamples)
    const int B = 1000;
    double *boots = (double *)malloc((size_t)B * sizeof(double));
    double *tmp = (double *)malloc((size_t)nk * sizeof(double));
    uint64_t rng = ((uint64_t)seed << 32) ^ 0x9e3779b97f4a7c15ULL;
    for (int b = 0; b < B; b++) {
        for (int i = 0; i < nk; i++) {
            rng ^= rng >> 12;
            rng ^= rng << 25;
            rng ^= rng >> 27;
            uint32_t idx = (uint32_t)((rng * 0x2545F4914F6CDD1DULL) >> 32) % (uint32_t)nk;
            tmp[i] = kept[idx];
        }
        qsort(tmp, (size_t)nk, sizeof(double), cmp_double);
        boots[b] = percentile_sorted(tmp, nk, 0.5);
    }
    qsort(boots, (size_t)B, sizeof(double), cmp_double);
    st.median_lo = percentile_sorted(boots, B, 0.025);
    st.median_hi = percentile_sorted(boots, B, 0.975);

    free(boots);
    free(tmp);
    free(kept);
    free(sorted);
    return st;
}

static id<MTLLibrary> load_metallib(id<MTLDevice> dev, const char *path) {
    NSString *nsPath = [NSString stringWithUTF8String:path];
    NSError *err = nil;
    NSData *data = [NSData dataWithContentsOfFile:nsPath options:0 error:&err];
    if (!data) {
        fprintf(stderr, "bench: failed to read %s: %s\n", path, [[err localizedDescription] UTF8String]);
        return nil;
    }
    dispatch_data_t ddata = dispatch_data_create([data bytes], [data length],
                                                 dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0),
                                                 DISPATCH_DATA_DESTRUCTOR_DEFAULT);
    id<MTLLibrary> lib = [dev newLibraryWithData:ddata error:&err];
    dispatch_release(ddata);
    if (!lib) {
        fprintf(stderr, "bench: newLibraryWithData failed: %s\n", [[err localizedDescription] UTF8String]);
        return nil;
    }
    return lib;
}

static id<MTLComputePipelineState> make_compute_pso(id<MTLDevice> dev, id<MTLLibrary> lib, const char *name) {
    NSString *fnName = [NSString stringWithUTF8String:name];
    id<MTLFunction> fn = [lib newFunctionWithName:fnName];
    if (!fn) {
        fprintf(stderr, "bench: missing function '%s'\n", name);
        return nil;
    }
    NSError *err = nil;
    id<MTLComputePipelineState> pso = [dev newComputePipelineStateWithFunction:fn error:&err];
    [fn release];
    if (!pso) {
        fprintf(stderr, "bench: newComputePipelineStateWithFunction(%s) failed: %s\n",
                name, [[err localizedDescription] UTF8String]);
        return nil;
    }
    return pso;
}

static void print_info(id<MTLDevice> dev) {
    printf("{\n");
    printf("  \"name\": \"%s\",\n", [[dev name] UTF8String]);
    printf("  \"architecture\": \"%s\",\n", [[[dev architecture] name] UTF8String]);
    printf("  \"registry_id\": %llu,\n", (unsigned long long)[dev registryID]);
    printf("  \"has_unified_memory\": %s,\n", [dev hasUnifiedMemory] ? "true" : "false");
    printf("  \"recommended_max_working_set_mb\": %.1f,\n", (double)[dev recommendedMaxWorkingSetSize] / (1024.0 * 1024.0));
    printf("  \"max_threadgroup_memory_length\": %lu,\n", (unsigned long)[dev maxThreadgroupMemoryLength]);
    MTLSize tg = [dev maxThreadsPerThreadgroup];
    printf("  \"max_threads_per_threadgroup\": [%lu, %lu, %lu],\n",
           (unsigned long)tg.width, (unsigned long)tg.height, (unsigned long)tg.depth);
    printf("  \"supports_apple7\": %s,\n", [dev supportsFamily:MTLGPUFamilyApple7] ? "true" : "false");
    printf("  \"supports_apple8\": %s,\n", [dev supportsFamily:MTLGPUFamilyApple8] ? "true" : "false");
    printf("  \"supports_apple9\": %s,\n", [dev supportsFamily:MTLGPUFamilyApple9] ? "true" : "false");
    printf("  \"supports_metal3\": %s\n", [dev supportsFamily:MTLGPUFamilyMetal3] ? "true" : "false");
    printf("}\n");
}

static double dispatch_compute_once(id<MTLCommandQueue> q, id<MTLComputePipelineState> pso,
                                    id<MTLBuffer> inb, id<MTLBuffer> outb, const PushConst *pc,
                                    NSUInteger threads, NSUInteger tg, double *wall_ns_out) {
    uint64_t t0 = monotonic_ns();
    id<MTLCommandBuffer> cb = [q commandBuffer];
    id<MTLComputeCommandEncoder> enc = [cb computeCommandEncoder];
    [enc setComputePipelineState:pso];
    [enc setBuffer:inb offset:0 atIndex:0];
    [enc setBuffer:outb offset:0 atIndex:1];
    [enc setBytes:pc length:sizeof(*pc) atIndex:2];
    MTLSize grid = MTLSizeMake(threads, 1, 1);
    MTLSize tgs = MTLSizeMake(tg, 1, 1);
    [enc dispatchThreads:grid threadsPerThreadgroup:tgs];
    [enc endEncoding];
    [cb commit];
    [cb waitUntilCompleted];
    uint64_t t1 = monotonic_ns();
    if (wall_ns_out) *wall_ns_out = (double)(t1 - t0);
    double gpu_s = [cb GPUEndTime] - [cb GPUStartTime];
    return gpu_s * 1e9;
}

static int cmd_time(id<MTLDevice> dev, int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: bench time METALLIB --shaders a,b,c,d --iters N --threads N --tg N --runs N\n");
        return 1;
    }
    const char *lib_path = argv[2];
    const char *shaders_arg = NULL;
    uint32_t iters = 552;
    NSUInteger threads = 65536;
    NSUInteger tg = 128;
    int runs = 60;
    int warmup = 10;
    int warmup_ms = 300;
    uint32_t seed = 1;
    size_t buf_bytes = 32ULL * 1024ULL * 1024ULL;

    for (int i = 3; i < argc; i++) {
        if (!strcmp(argv[i], "--shaders") && i + 1 < argc) shaders_arg = argv[++i];
        else if (!strcmp(argv[i], "--iters") && i + 1 < argc) iters = (uint32_t)strtoul(argv[++i], NULL, 0);
        else if (!strcmp(argv[i], "--threads") && i + 1 < argc) threads = (NSUInteger)strtoul(argv[++i], NULL, 0);
        else if (!strcmp(argv[i], "--tg") && i + 1 < argc) tg = (NSUInteger)strtoul(argv[++i], NULL, 0);
        else if (!strcmp(argv[i], "--runs") && i + 1 < argc) runs = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--warmup") && i + 1 < argc) warmup = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--warmup-ms") && i + 1 < argc) warmup_ms = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--seed") && i + 1 < argc) seed = (uint32_t)strtoul(argv[++i], NULL, 0);
        else if (!strcmp(argv[i], "--buf-mb") && i + 1 < argc) buf_bytes = (size_t)atoi(argv[++i]) * 1024ULL * 1024ULL;
    }
    if (!shaders_arg) {
        fprintf(stderr, "bench time: missing --shaders\n");
        return 1;
    }

    char *names[16];
    int nshaders = 0;
    char *copy = strdup(shaders_arg);
    for (char *tok = strtok(copy, ","); tok && nshaders < 16; tok = strtok(NULL, ",")) {
        names[nshaders++] = tok;
    }

    id<MTLLibrary> lib = load_metallib(dev, lib_path);
    if (!lib) { free(copy); return 1; }

    id<MTLCommandQueue> q = [dev newCommandQueue];
    id<MTLComputePipelineState> *psos = (id<MTLComputePipelineState> *)calloc((size_t)nshaders, sizeof(id<MTLComputePipelineState>));
    for (int i = 0; i < nshaders; i++) {
        psos[i] = make_compute_pso(dev, lib, names[i]);
        if (!psos[i]) return 1;
    }

    id<MTLBuffer> inb = [dev newBufferWithLength:buf_bytes options:MTLResourceStorageModeShared];
    id<MTLBuffer> outb = [dev newBufferWithLength:buf_bytes options:MTLResourceStorageModeShared];
    uint32_t *inp = (uint32_t *)[inb contents];
    size_t nwords = buf_bytes / sizeof(uint32_t);
    uint32_t rng = 0x12345678u ^ seed;
    for (size_t i = 0; i < nwords; i++) {
        rng = rng * 1664525u + 1013904223u;
        inp[i] = rng;
    }
    memset([outb contents], 0, buf_bytes);

    PushConst pc = { iters, seed, 2654435769u, 5u, 1.0000001f, 0.5f, 0u, 0u };

    // Warmup across all shaders until both count and duration thresholds are met
    uint64_t w0 = monotonic_ns();
    int wcount = 0;
    while (wcount < warmup || (monotonic_ns() - w0) < (uint64_t)warmup_ms * 1000000ULL) {
        for (int s = 0; s < nshaders; s++) {
            dispatch_compute_once(q, psos[s], inb, outb, &pc, threads, tg, NULL);
        }
        wcount++;
    }

    // Check output hash of each shader once
    uint64_t *hashes = (uint64_t *)calloc((size_t)nshaders, sizeof(uint64_t));
    for (int s = 0; s < nshaders; s++) {
        memset([outb contents], 0, 1024ULL * 1024ULL);
        dispatch_compute_once(q, psos[s], inb, outb, &pc, threads, tg, NULL);
        const uint32_t *outp = (const uint32_t *)[outb contents];
        uint64_t h = 1469598103934665603ULL;
        size_t check_n = (threads < 65536 ? threads : 65536);
        size_t base = 0x3f0000u;
        if (base + check_n > nwords) base = 0;
        for (size_t i = 0; i < check_n; i++) {
            h ^= outp[base + i];
            h *= 1099511628211ULL;
        }
        hashes[s] = h;
    }

    // Mirrored A/B/B/A interleaved sampling: even cycles run 0..n-1, odd cycles run n-1..0
    double **gpu_samples = (double **)malloc((size_t)nshaders * sizeof(double *));
    double **wall_samples = (double **)malloc((size_t)nshaders * sizeof(double *));
    for (int s = 0; s < nshaders; s++) {
        gpu_samples[s] = (double *)malloc((size_t)runs * sizeof(double));
        wall_samples[s] = (double *)malloc((size_t)runs * sizeof(double));
    }

    for (int r = 0; r < runs; r++) {
        int rev = (r & 1);
        for (int step = 0; step < nshaders; step++) {
            int s = rev ? (nshaders - 1 - step) : step;
            double wns = 0.0;
            double gns = dispatch_compute_once(q, psos[s], inb, outb, &pc, threads, tg, &wns);
            gpu_samples[s][r] = gns;
            wall_samples[s][r] = wns;
        }
    }

    printf("{\n");
    printf("  \"device\": \"%s\",\n", [[dev name] UTF8String]);
    printf("  \"iters\": %u, \"threads\": %lu, \"tg\": %lu, \"runs\": %d, \"order\": \"abba_mirrored\",\n",
           iters, (unsigned long)threads, (unsigned long)tg, runs);
    printf("  \"shaders\": [\n");
    for (int s = 0; s < nshaders; s++) {
        Stats gs = compute_stats(gpu_samples[s], runs, seed + (uint32_t)s);
        Stats ws = compute_stats(wall_samples[s], runs, seed + (uint32_t)s);
        printf("    {\n");
        printf("      \"name\": \"%s\", \"output_hash\": \"0x%016llx\",\n",
               names[s], (unsigned long long)hashes[s]);
        printf("      \"gpu_ns\": {\"n\": %d, \"rejected\": %d, \"median\": %.3f, \"median_lo\": %.3f, \"median_hi\": %.3f, \"mean\": %.3f, \"stddev\": %.3f, \"cv\": %.5f, \"min\": %.3f, \"p25\": %.3f, \"p75\": %.3f, \"p95\": %.3f, \"max\": %.3f},\n",
               gs.n_kept, gs.rejected, gs.median, gs.median_lo, gs.median_hi, gs.mean, gs.stddev, gs.cv, gs.min, gs.p25, gs.p75, gs.p95, gs.max);
        printf("      \"wall_ns\": {\"n\": %d, \"rejected\": %d, \"median\": %.3f, \"median_lo\": %.3f, \"median_hi\": %.3f, \"cv\": %.5f},\n",
               ws.n_kept, ws.rejected, ws.median, ws.median_lo, ws.median_hi, ws.cv);
        printf("      \"samples_gpu_ns\": [");
        for (int r = 0; r < runs; r++) {
            printf("%s%.1f", r ? "," : "", gpu_samples[s][r]);
        }
        printf("]\n");
        printf("    }%s\n", (s + 1 < nshaders) ? "," : "");
    }
    printf("  ]\n}\n");

    for (int s = 0; s < nshaders; s++) {
        free(gpu_samples[s]);
        free(wall_samples[s]);
        [psos[s] release];
    }
    free(gpu_samples);
    free(wall_samples);
    free(hashes);
    free(psos);
    [inb release];
    [outb release];
    [q release];
    [lib release];
    free(copy);
    return 0;
}

static int cmd_api(id<MTLDevice> dev, int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: bench api METALLIB [--runs N]\n");
        return 1;
    }
    const char *lib_path = argv[2];
    int runs = 60;
    for (int i = 3; i < argc; i++) {
        if (!strcmp(argv[i], "--runs") && i + 1 < argc) runs = atoi(argv[++i]);
    }

    id<MTLLibrary> lib = load_metallib(dev, lib_path);
    if (!lib) return 1;
    id<MTLCommandQueue> q = [dev newCommandQueue];

    id<MTLComputePipelineState> psoA = make_compute_pso(dev, lib, "api_nop_a");
    id<MTLComputePipelineState> psoB = make_compute_pso(dev, lib, "api_nop_b");
    if (!psoA || !psoB) return 1;

    id<MTLFunction> vsFn = [lib newFunctionWithName:@"api_vs_min"];
    id<MTLFunction> fsFn = [lib newFunctionWithName:@"api_fs_min_a"];
    id<MTLFunction> fsFnB = [lib newFunctionWithName:@"api_fs_min_b"];

    MTLRenderPipelineDescriptor *rpd = [[MTLRenderPipelineDescriptor alloc] init];
    [rpd setVertexFunction:vsFn];
    [rpd setFragmentFunction:fsFn];
    [[[rpd colorAttachments] objectAtIndexedSubscript:0] setPixelFormat:MTLPixelFormatRGBA8Unorm];
    NSError *err = nil;
    id<MTLRenderPipelineState> rpsoA = [dev newRenderPipelineStateWithDescriptor:rpd error:&err];
    [rpd setFragmentFunction:fsFnB];
    id<MTLRenderPipelineState> rpsoB = [dev newRenderPipelineStateWithDescriptor:rpd error:&err];
    [rpd release];
    [vsFn release];
    [fsFn release];
    [fsFnB release];
    if (!rpsoA || !rpsoB) {
        fprintf(stderr, "bench api: failed creating render pipelines: %s\n", [[err localizedDescription] UTF8String]);
        return 1;
    }

    MTLDepthStencilDescriptor *dsdA = [[MTLDepthStencilDescriptor alloc] init];
    [dsdA setDepthCompareFunction:MTLCompareFunctionAlways];
    [dsdA setDepthWriteEnabled:NO];
    id<MTLDepthStencilState> dssA = [dev newDepthStencilStateWithDescriptor:dsdA];
    [dsdA setDepthCompareFunction:MTLCompareFunctionLess];
    id<MTLDepthStencilState> dssB = [dev newDepthStencilStateWithDescriptor:dsdA];
    [dsdA release];

    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:256 height:256 mipmapped:NO];
    [td setUsage:MTLTextureUsageRenderTarget];
    [td setStorageMode:MTLStorageModePrivate];
    id<MTLTexture> rt = [dev newTextureWithDescriptor:td];

    id<MTLBuffer> bufA = [dev newBufferWithLength:4096 options:MTLResourceStorageModeShared];
    id<MTLBuffer> bufB = [dev newBufferWithLength:4096 options:MTLResourceStorageModeShared];
    id<MTLBuffer> outb = [dev newBufferWithLength:4096 options:MTLResourceStorageModeShared];
    PushConst pc = { 1, 1, 2654435769u, 5u, 1.0f, 0.5f, 0u, 0u };

    double *cb_empty_gpu = (double *)malloc((size_t)runs * sizeof(double));
    double *cb_empty_wall = (double *)malloc((size_t)runs * sizeof(double));
    double *comp_empty_gpu = (double *)malloc((size_t)runs * sizeof(double));
    double *comp_1000_pso = (double *)malloc((size_t)runs * sizeof(double));
    double *comp_2000_pso = (double *)malloc((size_t)runs * sizeof(double));
    double *comp_1000_buf = (double *)malloc((size_t)runs * sizeof(double));
    double *comp_2000_buf = (double *)malloc((size_t)runs * sizeof(double));
    double *render_empty_gpu = (double *)malloc((size_t)runs * sizeof(double));
    double *render_1000_pso = (double *)malloc((size_t)runs * sizeof(double));
    double *render_2000_pso = (double *)malloc((size_t)runs * sizeof(double));

    // Warmup
    for (int w = 0; w < 15; w++) {
        id<MTLCommandBuffer> cb = [q commandBuffer];
        id<MTLComputeCommandEncoder> enc = [cb computeCommandEncoder];
        [enc setComputePipelineState:psoA];
        [enc setBuffer:bufA offset:0 atIndex:0];
        [enc setBuffer:outb offset:0 atIndex:1];
        [enc setBytes:&pc length:sizeof(pc) atIndex:2];
        [enc dispatchThreads:MTLSizeMake(32, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
        [enc endEncoding];
        [cb commit];
        [cb waitUntilCompleted];
    }

    for (int r = 0; r < runs; r++) {
        @autoreleasepool {
            // 1. Empty compute command buffer
            uint64_t w0 = monotonic_ns();
            id<MTLCommandBuffer> cb = [q commandBuffer];
            [cb commit];
            [cb waitUntilCompleted];
            uint64_t w1 = monotonic_ns();
            cb_empty_gpu[r] = ([cb GPUEndTime] - [cb GPUStartTime]) * 1e9;
            cb_empty_wall[r] = (double)(w1 - w0);

            // 2. Single 1-threadgroup compute dispatch
            cb = [q commandBuffer];
            id<MTLComputeCommandEncoder> ce = [cb computeCommandEncoder];
            [ce setComputePipelineState:psoA];
            [ce setBuffer:bufA offset:0 atIndex:0];
            [ce setBuffer:outb offset:0 atIndex:1];
            [ce setBytes:&pc length:sizeof(pc) atIndex:2];
            [ce dispatchThreads:MTLSizeMake(32, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
            [ce endEncoding];
            [cb commit];
            [cb waitUntilCompleted];
            comp_empty_gpu[r] = ([cb GPUEndTime] - [cb GPUStartTime]) * 1e9;

            // 3. CPU+GPU compute PSO switch (1000 vs 2000 switches in one encoder, CPU encoding + GPU replay)
            for (int mode = 0; mode < 2; mode++) {
                int N = (mode == 0) ? 1000 : 2000;
                cb = [q commandBuffer];
                ce = [cb computeCommandEncoder];
                [ce setBuffer:bufA offset:0 atIndex:0];
                [ce setBuffer:outb offset:0 atIndex:1];
                [ce setBytes:&pc length:sizeof(pc) atIndex:2];
                for (int k = 0; k < N; k++) {
                    [ce setComputePipelineState:(k & 1) ? psoB : psoA];
                    [ce dispatchThreads:MTLSizeMake(32, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
                }
                [ce endEncoding];
                [cb commit];
                [cb waitUntilCompleted];
                double gns = ([cb GPUEndTime] - [cb GPUStartTime]) * 1e9;
                if (mode == 0) comp_1000_pso[r] = gns;
                else comp_2000_pso[r] = gns;
            }

            // 4. Buffer bind + dispatch (1000 vs 2000 with same PSO, alternating buffers)
            for (int mode = 0; mode < 2; mode++) {
                int N = (mode == 0) ? 1000 : 2000;
                cb = [q commandBuffer];
                ce = [cb computeCommandEncoder];
                [ce setComputePipelineState:psoA];
                [ce setBuffer:outb offset:0 atIndex:1];
                [ce setBytes:&pc length:sizeof(pc) atIndex:2];
                for (int k = 0; k < N; k++) {
                    [ce setBuffer:(k & 1) ? bufB : bufA offset:0 atIndex:0];
                    [ce dispatchThreads:MTLSizeMake(32, 1, 1) threadsPerThreadgroup:MTLSizeMake(32, 1, 1)];
                }
                [ce endEncoding];
                [cb commit];
                [cb waitUntilCompleted];
                double gns = ([cb GPUEndTime] - [cb GPUStartTime]) * 1e9;
                if (mode == 0) comp_1000_buf[r] = gns;
                else comp_2000_buf[r] = gns;
            }

            // 5. Render pass empty & PSO+DSS switch (500 vs 1000 draws in 1 render pass)
            MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
            [[[pass colorAttachments] objectAtIndexedSubscript:0] setTexture:rt];
            [[[pass colorAttachments] objectAtIndexedSubscript:0] setLoadAction:MTLLoadActionDontCare];
            [[[pass colorAttachments] objectAtIndexedSubscript:0] setStoreAction:MTLStoreActionStore];

            cb = [q commandBuffer];
            id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:pass];
            [re setRenderPipelineState:rpsoA];
            [re setDepthStencilState:dssA];
            [re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
            [re endEncoding];
            [cb commit];
            [cb waitUntilCompleted];
            render_empty_gpu[r] = ([cb GPUEndTime] - [cb GPUStartTime]) * 1e9;

            for (int mode = 0; mode < 2; mode++) {
                int N = (mode == 0) ? 500 : 1000;
                cb = [q commandBuffer];
                re = [cb renderCommandEncoderWithDescriptor:pass];
                for (int k = 0; k < N; k++) {
                    [re setRenderPipelineState:(k & 1) ? rpsoB : rpsoA];
                    [re setDepthStencilState:(k & 1) ? dssB : dssA];
                    [re drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
                }
                [re endEncoding];
                [cb commit];
                [cb waitUntilCompleted];
                double gns = ([cb GPUEndTime] - [cb GPUStartTime]) * 1e9;
                if (mode == 0) render_1000_pso[r] = gns;
                else render_2000_pso[r] = gns;
            }
        }
    }

    Stats s_cb_g = compute_stats(cb_empty_gpu, runs, 1);
    Stats s_cb_w = compute_stats(cb_empty_wall, runs, 2);
    Stats s_ce = compute_stats(comp_empty_gpu, runs, 3);
    Stats s_cp1 = compute_stats(comp_1000_pso, runs, 4);
    Stats s_cp2 = compute_stats(comp_2000_pso, runs, 5);
    Stats s_cb1 = compute_stats(comp_1000_buf, runs, 6);
    Stats s_cb2 = compute_stats(comp_2000_buf, runs, 7);
    Stats s_re = compute_stats(render_empty_gpu, runs, 8);
    Stats s_rp1 = compute_stats(render_1000_pso, runs, 9);
    Stats s_rp2 = compute_stats(render_2000_pso, runs, 10);

    printf("{\n");
    printf("  \"cb_empty_gpu_ns\": %.1f,\n", s_cb_g.median);
    printf("  \"cb_empty_wall_ns\": %.1f,\n", s_cb_w.median);
    printf("  \"compute_single_dispatch_gpu_ns\": %.1f,\n", s_ce.median);
    printf("  \"compute_pso_switch_plus_dispatch_ns\": %.1f,\n", (s_cp2.median - s_cp1.median) / 1000.0);
    printf("  \"compute_buf_rebind_plus_dispatch_ns\": %.1f,\n", (s_cb2.median - s_cb1.median) / 1000.0);
    printf("  \"render_single_draw_gpu_ns\": %.1f,\n", s_re.median);
    printf("  \"render_pso_dss_switch_plus_draw_ns\": %.1f\n", (s_rp2.median - s_rp1.median) / 500.0);
    printf("}\n");

    free(cb_empty_gpu); free(cb_empty_wall); free(comp_empty_gpu);
    free(comp_1000_pso); free(comp_2000_pso); free(comp_1000_buf); free(comp_2000_buf);
    free(render_empty_gpu); free(render_1000_pso); free(render_2000_pso);
    [rt release]; [bufA release]; [bufB release]; [outb release];
    [dssA release]; [dssB release]; [rpsoA release]; [rpsoB release];
    [psoA release]; [psoB release]; [q release]; [lib release];
    return 0;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) {
            fprintf(stderr, "usage: bench <info|time|api> ...\n");
            return 1;
        }
        id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
        if (!dev) {
            fprintf(stderr, "bench: no Metal device found\n");
            return 1;
        }
        if (!strcmp(argv[1], "info")) {
            print_info(dev);
            [dev release];
            return 0;
        } else if (!strcmp(argv[1], "time")) {
            int rc = cmd_time(dev, argc, argv);
            [dev release];
            return rc;
        } else if (!strcmp(argv[1], "api")) {
            int rc = cmd_api(dev, argc, argv);
            [dev release];
            return rc;
        }
        fprintf(stderr, "bench: unknown command '%s'\n", argv[1]);
        [dev release];
        return 1;
    }
}
