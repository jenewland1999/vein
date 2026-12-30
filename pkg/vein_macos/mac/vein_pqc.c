#include "vein_pqc.h"

#include <Security/SecRandom.h>
#include <pthread.h>
#include <string.h>

#define MLKEM_Q 3329
#define MLKEM_N 256
#define MLKEM_K 4
#define MLKEM_DU 11
#define MLKEM_DV 5

static void secure_zero(void *ptr, size_t len) {
    volatile uint8_t *p = (volatile uint8_t *)ptr;
    while (len--) *p++ = 0;
}

// ============================================================================
// FIPS 202: Keccak-f[1600], SHA3-256, SHA3-512, SHAKE128, SHAKE256
// ============================================================================
typedef struct {
    uint64_t s[25];
    size_t rate;
    size_t pos;
} KeccakCtx;

static const uint64_t KECCAK_RC[24] = {
    0x0000000000000001ULL, 0x0000000000008082ULL, 0x800000000000808aULL,
    0x8000000080008000ULL, 0x000000000000808bULL, 0x0000000080000001ULL,
    0x8000000080008081ULL, 0x8000000000008009ULL, 0x000000000000008aULL,
    0x0000000000000088ULL, 0x0000000080008009ULL, 0x000000008000000aULL,
    0x000000008000808bULL, 0x800000000000008bULL, 0x8000000000008089ULL,
    0x8000000000008003ULL, 0x8000000000008002ULL, 0x8000000000000080ULL,
    0x000000000000800aULL, 0x800000008000000aULL, 0x8000000080008081ULL,
    0x8000000000008080ULL, 0x0000000080000001ULL, 0x8000000080008008ULL
};

static const unsigned KECCAK_RHO[24] = {
    1, 3, 6, 10, 15, 21, 28, 36, 45, 55, 2, 14,
    27, 41, 56, 8, 25, 43, 62, 18, 39, 61, 20, 44
};

static const unsigned KECCAK_PI[24] = {
    10, 7, 11, 17, 18, 3, 5, 16, 8, 21, 24, 4,
    15, 23, 19, 13, 12, 2, 20, 14, 22, 9, 6, 1
};

static inline uint64_t rotl64(uint64_t x, unsigned n) {
    return (x << n) | (x >> (64u - n));
}

static void keccak_f1600(uint64_t st[25]) {
    uint64_t bc[5];
    for (int r = 0; r < 24; r++) {
        for (int i = 0; i < 5; i++) {
            bc[i] = st[i] ^ st[i + 5] ^ st[i + 10] ^ st[i + 15] ^ st[i + 20];
        }
        for (int i = 0; i < 5; i++) {
            uint64_t t = bc[(i + 4) % 5] ^ rotl64(bc[(i + 1) % 5], 1u);
            for (int j = 0; j < 25; j += 5) st[j + i] ^= t;
        }
        uint64_t t = st[1];
        for (int i = 0; i < 24; i++) {
            unsigned j = KECCAK_PI[i];
            bc[0] = st[j];
            st[j] = rotl64(t, KECCAK_RHO[i]);
            t = bc[0];
        }
        for (int j = 0; j < 25; j += 5) {
            for (int i = 0; i < 5; i++) bc[i] = st[j + i];
            for (int i = 0; i < 5; i++) {
                st[j + i] ^= (~bc[(i + 1) % 5]) & bc[(i + 2) % 5];
            }
        }
        st[0] ^= KECCAK_RC[r];
    }
}

static void keccak_init(KeccakCtx *ctx, size_t rate) {
    memset(ctx->s, 0, sizeof(ctx->s));
    ctx->rate = rate;
    ctx->pos = 0;
}

static void keccak_absorb(KeccakCtx *ctx, const uint8_t *in, size_t len) {
    for (size_t i = 0; i < len; i++) {
        ctx->s[ctx->pos >> 3] ^= ((uint64_t)in[i]) << (8u * (ctx->pos & 7u));
        ctx->pos++;
        if (ctx->pos == ctx->rate) {
            keccak_f1600(ctx->s);
            ctx->pos = 0;
        }
    }
}

static void keccak_finalize(KeccakCtx *ctx, uint8_t domain) {
    ctx->s[ctx->pos >> 3] ^= ((uint64_t)domain) << (8u * (ctx->pos & 7u));
    ctx->s[(ctx->rate - 1u) >> 3] ^= 0x80ULL << (8u * ((ctx->rate - 1u) & 7u));
    keccak_f1600(ctx->s);
    ctx->pos = 0;
}

static void keccak_squeeze(KeccakCtx *ctx, uint8_t *out, size_t len) {
    for (size_t i = 0; i < len; i++) {
        if (ctx->pos == ctx->rate) {
            keccak_f1600(ctx->s);
            ctx->pos = 0;
        }
        out[i] = (uint8_t)(ctx->s[ctx->pos >> 3] >> (8u * (ctx->pos & 7u)));
        ctx->pos++;
    }
}

void vein_pqc_sha3_256(const uint8_t *in, size_t in_len, uint8_t out[32]) {
    KeccakCtx ctx;
    keccak_init(&ctx, 136u);
    keccak_absorb(&ctx, in, in_len);
    keccak_finalize(&ctx, 0x06u);
    keccak_squeeze(&ctx, out, 32u);
}

void vein_pqc_sha3_512(const uint8_t *in, size_t in_len, uint8_t out[64]) {
    KeccakCtx ctx;
    keccak_init(&ctx, 72u);
    keccak_absorb(&ctx, in, in_len);
    keccak_finalize(&ctx, 0x06u);
    keccak_squeeze(&ctx, out, 64u);
}

void vein_pqc_shake128(const uint8_t *in, size_t in_len, uint8_t *out, size_t out_len) {
    KeccakCtx ctx;
    keccak_init(&ctx, 168u);
    keccak_absorb(&ctx, in, in_len);
    keccak_finalize(&ctx, 0x1fu);
    keccak_squeeze(&ctx, out, out_len);
}

void vein_pqc_shake256(const uint8_t *in, size_t in_len, uint8_t *out, size_t out_len) {
    KeccakCtx ctx;
    keccak_init(&ctx, 136u);
    keccak_absorb(&ctx, in, in_len);
    keccak_finalize(&ctx, 0x1fu);
    keccak_squeeze(&ctx, out, out_len);
}

// ============================================================================
// FIPS 203 ML-KEM-1024 Arithmetic, NTT, Encoding & Sampling
// ============================================================================
typedef struct {
    int16_t c[MLKEM_N];
} Poly;

static pthread_once_t g_zeta_once = PTHREAD_ONCE_INIT;
static int16_t g_zeta_ntt[128];
static int16_t g_zeta_mul[128];

static inline int16_t mod_q(int32_t x) {
    int32_t r = x % MLKEM_Q;
    if (r < 0) r += MLKEM_Q;
    return (int16_t)r;
}

static uint32_t bitrev7(uint32_t x) {
    uint32_t r = 0;
    for (int i = 0; i < 7; i++) {
        r = (r << 1) | (x & 1u);
        x >>= 1;
    }
    return r;
}

static int16_t pow_mod_q(int32_t base, uint32_t exp) {
    int32_t res = 1;
    base = mod_q(base);
    while (exp > 0) {
        if (exp & 1u) res = (res * base) % MLKEM_Q;
        base = (base * base) % MLKEM_Q;
        exp >>= 1;
    }
    return (int16_t)res;
}

static void init_zetas_impl(void) {
    for (uint32_t i = 0; i < 128u; i++) {
        uint32_t br = bitrev7(i);
        g_zeta_ntt[i] = pow_mod_q(17, br);
        g_zeta_mul[i] = pow_mod_q(17, 2u * br + 1u);
    }
}

static void ensure_zetas(void) {
    pthread_once(&g_zeta_once, init_zetas_impl);
}

static void poly_ntt(Poly *p) {
    int k = 1;
    for (int len = 128; len >= 2; len >>= 1) {
        for (int start = 0; start < 256; start += 2 * len) {
            int32_t zeta = g_zeta_ntt[k++];
            for (int j = start; j < start + len; j++) {
                int32_t t = (zeta * (int32_t)p->c[j + len]) % MLKEM_Q;
                p->c[j + len] = mod_q((int32_t)p->c[j] - t);
                p->c[j] = mod_q((int32_t)p->c[j] + t);
            }
        }
    }
}

static void poly_invntt(Poly *p) {
    int k = 127;
    for (int len = 2; len <= 128; len <<= 1) {
        for (int start = 0; start < 256; start += 2 * len) {
            int32_t zeta = g_zeta_ntt[k--];
            for (int j = start; j < start + len; j++) {
                int32_t t = p->c[j];
                p->c[j] = mod_q(t + (int32_t)p->c[j + len]);
                p->c[j + len] = mod_q(zeta * ((int32_t)p->c[j + len] - t));
            }
        }
    }
    for (int j = 0; j < 256; j++) {
        p->c[j] = mod_q((int32_t)p->c[j] * 3303);
    }
}

static void poly_mul_acc_ntt(Poly *acc, const Poly *a, const Poly *b) {
    for (int i = 0; i < 128; i++) {
        int32_t a0 = a->c[2 * i], a1 = a->c[2 * i + 1];
        int32_t b0 = b->c[2 * i], b1 = b->c[2 * i + 1];
        int32_t gamma = g_zeta_mul[i];
        int32_t c0 = (a0 * b0 + ((a1 * b1) % MLKEM_Q) * gamma) % MLKEM_Q;
        int32_t c1 = (a0 * b1 + a1 * b0) % MLKEM_Q;
        acc->c[2 * i] = mod_q((int32_t)acc->c[2 * i] + c0);
        acc->c[2 * i + 1] = mod_q((int32_t)acc->c[2 * i + 1] + c1);
    }
}

static void poly_add(Poly *out, const Poly *a, const Poly *b) {
    for (int i = 0; i < 256; i++) out->c[i] = mod_q((int32_t)a->c[i] + (int32_t)b->c[i]);
}

static void poly_sub(Poly *out, const Poly *a, const Poly *b) {
    for (int i = 0; i < 256; i++) out->c[i] = mod_q((int32_t)a->c[i] - (int32_t)b->c[i]);
}

static inline uint32_t compress_u(int16_t x, unsigned d) {
    uint64_t num = (((uint64_t)(uint16_t)x) << d) + 1664ULL;
    return (uint32_t)((num / (uint64_t)MLKEM_Q) & ((1ULL << d) - 1ULL));
}

static inline int16_t decompress_u(uint32_t y, unsigned d) {
    return (int16_t)((y * (uint32_t)MLKEM_Q + (1u << (d - 1u))) >> d);
}

static void byte_encode(const int16_t f[MLKEM_N], unsigned d, uint8_t *out) {
    memset(out, 0, 32u * d);
    size_t bitpos = 0;
    for (int i = 0; i < MLKEM_N; i++) {
        uint32_t v = (uint32_t)(uint16_t)f[i];
        for (unsigned b = 0; b < d; b++) {
            if ((v >> b) & 1u) out[bitpos >> 3] |= (uint8_t)(1u << (bitpos & 7u));
            bitpos++;
        }
    }
}

static int byte_decode(const uint8_t *in, unsigned d, int check_q, int16_t f[MLKEM_N]) {
    size_t bitpos = 0;
    for (int i = 0; i < MLKEM_N; i++) {
        uint32_t v = 0;
        for (unsigned b = 0; b < d; b++) {
            uint32_t bit = (uint32_t)((in[bitpos >> 3] >> (bitpos & 7u)) & 1u);
            v |= (bit << b);
            bitpos++;
        }
        if (check_q && v >= (uint32_t)MLKEM_Q) return -1;
        f[i] = (int16_t)(d == 12u ? (v % (uint32_t)MLKEM_Q) : v);
    }
    return 0;
}

static void sample_ntt(const uint8_t rho[32], uint8_t j_idx, uint8_t i_idx, Poly *out) {
    uint8_t seed[34];
    memcpy(seed, rho, 32u);
    seed[32] = j_idx;
    seed[33] = i_idx;
    KeccakCtx ctx;
    keccak_init(&ctx, 168u);
    keccak_absorb(&ctx, seed, sizeof(seed));
    keccak_finalize(&ctx, 0x1fu);

    int idx = 0;
    uint8_t b[3];
    while (idx < MLKEM_N) {
        keccak_squeeze(&ctx, b, 3u);
        uint32_t d1 = (uint32_t)b[0] + 256u * (uint32_t)(b[1] & 0x0fu);
        uint32_t d2 = (uint32_t)(b[1] >> 4) + 16u * (uint32_t)b[2];
        if (d1 < (uint32_t)MLKEM_Q) out->c[idx++] = (int16_t)d1;
        if (d2 < (uint32_t)MLKEM_Q && idx < MLKEM_N) out->c[idx++] = (int16_t)d2;
    }
}

static void sample_cbd2(const uint8_t sigma[32], uint8_t nonce, Poly *out) {
    uint8_t in[33];
    uint8_t buf[128];
    memcpy(in, sigma, 32u);
    in[32] = nonce;
    vein_pqc_shake256(in, sizeof(in), buf, sizeof(buf));
    for (int i = 0; i < 128; i++) {
        uint8_t byte = buf[i];
        int32_t x0 = (byte & 1u) + ((byte >> 1) & 1u);
        int32_t y0 = ((byte >> 2) & 1u) + ((byte >> 3) & 1u);
        int32_t x1 = ((byte >> 4) & 1u) + ((byte >> 5) & 1u);
        int32_t y1 = ((byte >> 6) & 1u) + ((byte >> 7) & 1u);
        out->c[2 * i] = mod_q(x0 - y0);
        out->c[2 * i + 1] = mod_q(x1 - y1);
    }
    secure_zero(in, sizeof(in));
    secure_zero(buf, sizeof(buf));
}

// ============================================================================
// FIPS 203 K-PKE & ML-KEM-1024 KeyGen / Encaps / Decaps
// ============================================================================
static void kpke_keygen(const uint8_t d[32], uint8_t ek[VEIN_MLKEM1024_EK_BYTES], uint8_t dk_pke[1536]) {
    uint8_t dk_in[33], g_out[64];
    memcpy(dk_in, d, 32u);
    dk_in[32] = (uint8_t)MLKEM_K;
    vein_pqc_sha3_512(dk_in, sizeof(dk_in), g_out);
    const uint8_t *rho = g_out;
    const uint8_t *sigma = g_out + 32;

    Poly s[MLKEM_K], e[MLKEM_K], a_ij, t;
    uint8_t nonce = 0;
    for (int i = 0; i < MLKEM_K; i++) {
        sample_cbd2(sigma, nonce++, &s[i]);
        poly_ntt(&s[i]);
    }
    for (int i = 0; i < MLKEM_K; i++) {
        sample_cbd2(sigma, nonce++, &e[i]);
        poly_ntt(&e[i]);
    }
    for (int i = 0; i < MLKEM_K; i++) {
        memset(&t, 0, sizeof(t));
        for (int j = 0; j < MLKEM_K; j++) {
            sample_ntt(rho, (uint8_t)j, (uint8_t)i, &a_ij);
            poly_mul_acc_ntt(&t, &a_ij, &s[j]);
        }
        poly_add(&t, &t, &e[i]);
        byte_encode(t.c, 12u, ek + (size_t)i * 384u);
        byte_encode(s[i].c, 12u, dk_pke + (size_t)i * 384u);
    }
    memcpy(ek + 1536u, rho, 32u);
    secure_zero(dk_in, sizeof(dk_in));
    secure_zero(g_out, sizeof(g_out));
    secure_zero(s, sizeof(s));
    secure_zero(e, sizeof(e));
}

static int kpke_encrypt(const uint8_t ek[VEIN_MLKEM1024_EK_BYTES], const uint8_t m[32],
                        const uint8_t r[32], uint8_t ct[VEIN_MLKEM1024_CT_BYTES]) {
    Poly t_hat[MLKEM_K], y[MLKEM_K], e1[MLKEM_K], e2, a_ji, u, v, mu;
    for (int i = 0; i < MLKEM_K; i++) {
        if (byte_decode(ek + (size_t)i * 384u, 12u, 1, t_hat[i].c) != 0) return -1;
    }
    const uint8_t *rho = ek + 1536u;

    uint8_t nonce = 0;
    for (int i = 0; i < MLKEM_K; i++) {
        sample_cbd2(r, nonce++, &y[i]);
        poly_ntt(&y[i]);
    }
    for (int i = 0; i < MLKEM_K; i++) sample_cbd2(r, nonce++, &e1[i]);
    sample_cbd2(r, nonce++, &e2);

    Poly comp;
    for (int i = 0; i < MLKEM_K; i++) {
        memset(&u, 0, sizeof(u));
        for (int j = 0; j < MLKEM_K; j++) {
            sample_ntt(rho, (uint8_t)i, (uint8_t)j, &a_ji);
            poly_mul_acc_ntt(&u, &a_ji, &y[j]);
        }
        poly_invntt(&u);
        poly_add(&u, &u, &e1[i]);
        for (int n = 0; n < MLKEM_N; n++) comp.c[n] = (int16_t)compress_u(u.c[n], MLKEM_DU);
        byte_encode(comp.c, MLKEM_DU, ct + (size_t)i * 352u);
    }

    memset(&v, 0, sizeof(v));
    for (int i = 0; i < MLKEM_K; i++) poly_mul_acc_ntt(&v, &t_hat[i], &y[i]);
    poly_invntt(&v);
    byte_decode(m, 1u, 0, mu.c);
    for (int n = 0; n < MLKEM_N; n++) mu.c[n] = decompress_u((uint32_t)(uint16_t)mu.c[n], 1u);
    poly_add(&v, &v, &e2);
    poly_add(&v, &v, &mu);
    for (int n = 0; n < MLKEM_N; n++) comp.c[n] = (int16_t)compress_u(v.c[n], MLKEM_DV);
    byte_encode(comp.c, MLKEM_DV, ct + 1408u);

    secure_zero(y, sizeof(y));
    secure_zero(e1, sizeof(e1));
    secure_zero(&e2, sizeof(e2));
    return 0;
}

static void kpke_decrypt(const uint8_t dk_pke[1536], const uint8_t ct[VEIN_MLKEM1024_CT_BYTES],
                         uint8_t m[32]) {
    Poly s_hat, u, v, acc, w;
    memset(&acc, 0, sizeof(acc));
    for (int i = 0; i < MLKEM_K; i++) {
        byte_decode(dk_pke + (size_t)i * 384u, 12u, 0, s_hat.c);
        byte_decode(ct + (size_t)i * 352u, MLKEM_DU, 0, u.c);
        for (int n = 0; n < MLKEM_N; n++) u.c[n] = decompress_u((uint32_t)(uint16_t)u.c[n], MLKEM_DU);
        poly_ntt(&u);
        poly_mul_acc_ntt(&acc, &s_hat, &u);
    }
    poly_invntt(&acc);
    byte_decode(ct + 1408u, MLKEM_DV, 0, v.c);
    for (int n = 0; n < MLKEM_N; n++) v.c[n] = decompress_u((uint32_t)(uint16_t)v.c[n], MLKEM_DV);
    poly_sub(&w, &v, &acc);
    for (int n = 0; n < MLKEM_N; n++) w.c[n] = (int16_t)compress_u(w.c[n], 1u);
    byte_encode(w.c, 1u, m);
    secure_zero(&s_hat, sizeof(s_hat));
}

int vein_pqc_mlkem1024_keygen(uint8_t ek[VEIN_MLKEM1024_EK_BYTES],
                              uint8_t dk[VEIN_MLKEM1024_DK_BYTES]) {
    if (!ek || !dk) return -1;
    ensure_zetas();
    uint8_t coins[64];
    if (SecRandomCopyBytes(kSecRandomDefault, sizeof(coins), coins) != errSecSuccess) {
        return -1;
    }
    kpke_keygen(coins, ek, dk);
    memcpy(dk + 1536u, ek, VEIN_MLKEM1024_EK_BYTES);
    vein_pqc_sha3_256(ek, VEIN_MLKEM1024_EK_BYTES, dk + 3104u);
    memcpy(dk + 3136u, coins + 32u, 32u);
    secure_zero(coins, sizeof(coins));
    return 0;
}

int vein_pqc_mlkem1024_encap(const uint8_t ek[VEIN_MLKEM1024_EK_BYTES],
                             uint8_t ct[VEIN_MLKEM1024_CT_BYTES],
                             uint8_t ss[VEIN_MLKEM1024_SS_BYTES]) {
    if (!ek || !ct || !ss) return -1;
    ensure_zetas();
    uint8_t m[32], buf[64], kr[64];
    if (SecRandomCopyBytes(kSecRandomDefault, sizeof(m), m) != errSecSuccess) return -1;
    memcpy(buf, m, 32u);
    vein_pqc_sha3_256(ek, VEIN_MLKEM1024_EK_BYTES, buf + 32u);
    vein_pqc_sha3_512(buf, sizeof(buf), kr);
    int rc = kpke_encrypt(ek, m, kr + 32u, ct);
    if (rc == 0) memcpy(ss, kr, 32u);
    secure_zero(m, sizeof(m));
    secure_zero(buf, sizeof(buf));
    secure_zero(kr, sizeof(kr));
    return rc;
}

int vein_pqc_mlkem1024_decap(const uint8_t dk[VEIN_MLKEM1024_DK_BYTES],
                             const uint8_t ct[VEIN_MLKEM1024_CT_BYTES],
                             uint8_t ss[VEIN_MLKEM1024_SS_BYTES]) {
    if (!dk || !ct || !ss) return -1;
    ensure_zetas();
    const uint8_t *dk_pke = dk;
    const uint8_t *ek_pke = dk + 1536u;
    const uint8_t *h = dk + 3104u;
    const uint8_t *z = dk + 3136u;

    uint8_t h_check[32];
    vein_pqc_sha3_256(ek_pke, VEIN_MLKEM1024_EK_BYTES, h_check);
    uint8_t hdiff = 0;
    for (size_t i = 0; i < 32u; i++) hdiff |= (uint8_t)(h_check[i] ^ h[i]);
    if (hdiff != 0) return -1;

    uint8_t m_prime[32], buf[64], kr_prime[64], k_bar[32];
    uint8_t zc[32u + VEIN_MLKEM1024_CT_BYTES];
    uint8_t ct_prime[VEIN_MLKEM1024_CT_BYTES];

    kpke_decrypt(dk_pke, ct, m_prime);
    memcpy(buf, m_prime, 32u);
    memcpy(buf + 32u, h, 32u);
    vein_pqc_sha3_512(buf, sizeof(buf), kr_prime);

    memcpy(zc, z, 32u);
    memcpy(zc + 32u, ct, VEIN_MLKEM1024_CT_BYTES);
    vein_pqc_shake256(zc, sizeof(zc), k_bar, 32u);

    if (kpke_encrypt(ek_pke, m_prime, kr_prime + 32u, ct_prime) != 0) {
        secure_zero(m_prime, sizeof(m_prime));
        secure_zero(kr_prime, sizeof(kr_prime));
        secure_zero(k_bar, sizeof(k_bar));
        return -1;
    }

    uint8_t diff = 0;
    for (size_t i = 0; i < VEIN_MLKEM1024_CT_BYTES; i++) {
        diff |= (uint8_t)(ct[i] ^ ct_prime[i]);
    }
    // Constant-time select: mask = 0xFF if diff != 0 (implicit reject), else 0x00
    uint8_t mask = (uint8_t)(0u - (uint8_t)((diff | (uint8_t)(0u - diff)) >> 7));
    for (size_t i = 0; i < 32u; i++) {
        ss[i] = (uint8_t)((kr_prime[i] & (uint8_t)(~mask)) | (k_bar[i] & mask));
    }

    secure_zero(m_prime, sizeof(m_prime));
    secure_zero(buf, sizeof(buf));
    secure_zero(kr_prime, sizeof(kr_prime));
    secure_zero(k_bar, sizeof(k_bar));
    secure_zero(zc, sizeof(zc));
    return 0;
}
