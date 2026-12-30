#ifndef VEIN_PQC_H
#define VEIN_PQC_H

#include <stddef.h>
#include <stdint.h>

#define VEIN_MLKEM1024_EK_BYTES 1568u
#define VEIN_MLKEM1024_DK_BYTES 3168u
#define VEIN_MLKEM1024_CT_BYTES 1568u
#define VEIN_MLKEM1024_SS_BYTES 32u

// FIPS 202 SHA-3 & SHAKE primitives
void vein_pqc_sha3_256(const uint8_t *in, size_t in_len, uint8_t out[32]);
void vein_pqc_sha3_512(const uint8_t *in, size_t in_len, uint8_t out[64]);
void vein_pqc_shake128(const uint8_t *in, size_t in_len, uint8_t *out, size_t out_len);
void vein_pqc_shake256(const uint8_t *in, size_t in_len, uint8_t *out, size_t out_len);

// FIPS 203 ML-KEM-1024 (k=4, n=256, q=3329, eta1=2, eta2=2, du=11, dv=5)
// Returns 0 on success, -1 on error (invalid key or CSPRNG failure).
int vein_pqc_mlkem1024_keygen(uint8_t ek[VEIN_MLKEM1024_EK_BYTES],
                              uint8_t dk[VEIN_MLKEM1024_DK_BYTES]);
int vein_pqc_mlkem1024_encap(const uint8_t ek[VEIN_MLKEM1024_EK_BYTES],
                             uint8_t ct[VEIN_MLKEM1024_CT_BYTES],
                             uint8_t ss[VEIN_MLKEM1024_SS_BYTES]);
int vein_pqc_mlkem1024_decap(const uint8_t dk[VEIN_MLKEM1024_DK_BYTES],
                             const uint8_t ct[VEIN_MLKEM1024_CT_BYTES],
                             uint8_t ss[VEIN_MLKEM1024_SS_BYTES]);

#endif
