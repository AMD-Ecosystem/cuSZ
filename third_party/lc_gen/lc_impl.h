#pragma once

#include <cstddef>
#include <cstdint>

#include "mem/buf_lc.hh"

#if defined(__CUDACC__) || defined(__HIPCC__)
__global__ void d_reset_tcms_comp();
__global__ void d_reset_rtr_comp();
__global__ void d_reset_bitr_comp();
__global__ void d_reset_drh_comp();
__global__ void d_reset_tcms_decomp();
__global__ void d_reset_rtr_decomp();
__global__ void d_reset_bitr_decomp();
__global__ void d_reset_drh_decomp();

__global__ void d_encode_tcms(
    const unsigned char* const __restrict__ input, const int insize,
    unsigned char* const __restrict__ output, int* const __restrict__ outsize,
    int* const __restrict__ fullcarry);
__global__ void d_encode_rtr(
    const unsigned char* const __restrict__ input, const int insize,
    unsigned char* const __restrict__ output, int* const __restrict__ outsize,
    int* const __restrict__ fullcarry);
__global__ void d_encode_bitr(
    const unsigned char* const __restrict__ input, const int insize,
    unsigned char* const __restrict__ output, int* const __restrict__ outsize,
    int* const __restrict__ fullcarry);
__global__ void d_encode_drh(
    const unsigned char* const __restrict__ input, const int insize,
    unsigned char* const __restrict__ output, int* const __restrict__ outsize,
    int* const __restrict__ fullcarry);

__global__ void d_decode_tcms(
    const unsigned char* const __restrict__ input, unsigned char* const __restrict__ output,
    int* const __restrict__ g_outsize);
__global__ void d_decode_rtr(
    const unsigned char* const __restrict__ input, unsigned char* const __restrict__ output,
    int* const __restrict__ g_outsize);
__global__ void d_decode_bitr(
    const unsigned char* const __restrict__ input, unsigned char* const __restrict__ output,
    int* const __restrict__ g_outsize);
__global__ void d_decode_drh(
    const unsigned char* const __restrict__ input, unsigned char* const __restrict__ output,
    int* const __restrict__ g_outsize);
#endif
