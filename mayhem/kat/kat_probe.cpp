// mayhem/kat/kat_probe.cpp -- known-answer probe for FreeImage.
// Dynamically linked (default), no file I/O: fixed embedded bytes -> FreeImage decode ->
// exact asserted values (width/height/bpp/pixel-checksum, and multi-page count). Used as the
// PATCH-grade behavioral oracle by mayhem/test.sh: a neutered (exit(0)) program prints nothing,
// so the exact-string grep in test.sh fails.
#include "FreeImage.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>

static const unsigned char KAT_PNG[] = {
  137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,12,
  0,0,0,9,8,2,0,0,0,137,218,90,3,0,0,0,9,112,72,89,
  115,0,0,11,19,0,0,11,19,1,0,154,156,24,0,0,0,46,73,68,
  65,84,24,149,99,100,248,159,45,206,192,43,206,192,7,39,37,208,185,124,
  44,12,15,62,49,16,2,44,12,15,62,83,77,17,245,172,163,154,73,15,
  9,43,2,0,47,206,17,181,27,73,47,29,0,0,0,0,73,69,78,68,
  174,66,96,130
};
static const unsigned KAT_PNG_len = 124;

static const unsigned char KAT_TIF_MULTI[] = {
  73,73,42,0,124,0,0,0,128,0,31,230,176,184,0,27,5,7,65,96,
  224,8,76,24,49,6,132,66,162,48,232,96,1,190,93,137,194,225,177,168,
  124,46,53,18,134,71,64,11,242,132,130,55,25,135,201,226,16,200,84,164,
  0,159,33,200,35,242,176,116,118,51,38,145,31,198,179,121,164,182,89,61,
  149,131,101,197,241,68,154,101,8,155,79,230,116,40,48,0,126,26,158,74,
  169,146,170,164,136,63,30,168,207,169,114,136,168,0,1,71,165,82,40,53,
  24,236,4,0,20,0,254,0,4,0,1,0,0,0,2,0,0,0,0,1,
  3,0,1,0,0,0,12,0,0,0,1,1,3,0,1,0,0,0,9,0,
  0,0,2,1,3,0,3,0,0,0,130,1,0,0,3,1,3,0,1,0,
  0,0,5,0,0,0,6,1,3,0,1,0,0,0,2,0,0,0,10,1,
  3,0,1,0,0,0,1,0,0,0,17,1,4,0,1,0,0,0,8,0,
  0,0,18,1,3,0,1,0,0,0,1,0,0,0,21,1,3,0,1,0,
  0,0,3,0,0,0,22,1,3,0,1,0,0,0,227,0,0,0,23,1,
  4,0,1,0,0,0,115,0,0,0,26,1,5,0,1,0,0,0,114,1,
  0,0,27,1,5,0,1,0,0,0,122,1,0,0,28,1,3,0,1,0,
  0,0,1,0,0,0,29,1,2,0,7,0,0,0,142,1,0,0,40,1,
  3,0,1,0,0,0,2,0,0,0,41,1,3,0,2,0,0,0,0,0,
  0,0,61,1,3,0,1,0,0,0,2,0,0,0,83,1,3,0,3,0,
  0,0,136,1,0,0,8,2,0,0,72,0,0,0,1,0,0,0,72,0,
  0,0,1,0,0,0,8,0,8,0,8,0,1,0,1,0,1,0,80,97,
  103,101,32,48,0,128,0,31,230,176,184,0,27,5,7,65,96,224,8,76,
  24,49,6,132,66,162,48,232,96,1,190,93,137,194,225,177,168,124,46,53,
  18,134,71,64,11,242,132,130,55,25,135,201,226,16,200,84,164,0,159,33,
  200,35,242,176,116,118,51,38,145,31,198,179,121,164,182,89,61,149,131,101,
  197,241,68,154,101,8,155,79,230,116,40,48,0,126,26,158,74,169,146,170,
  164,136,63,30,168,207,169,114,136,168,0,1,71,165,82,40,53,24,236,4,
  20,0,254,0,4,0,1,0,0,0,2,0,0,0,0,1,3,0,1,0,
  0,0,12,0,0,0,1,1,3,0,1,0,0,0,9,0,0,0,2,1,
  3,0,3,0,0,0,14,3,0,0,3,1,3,0,1,0,0,0,5,0,
  0,0,6,1,3,0,1,0,0,0,2,0,0,0,10,1,3,0,1,0,
  0,0,1,0,0,0,17,1,4,0,1,0,0,0,149,1,0,0,18,1,
  3,0,1,0,0,0,1,0,0,0,21,1,3,0,1,0,0,0,3,0,
  0,0,22,1,3,0,1,0,0,0,227,0,0,0,23,1,4,0,1,0,
  0,0,115,0,0,0,26,1,5,0,1,0,0,0,254,2,0,0,27,1,
  5,0,1,0,0,0,6,3,0,0,28,1,3,0,1,0,0,0,1,0,
  0,0,29,1,2,0,7,0,0,0,26,3,0,0,40,1,3,0,1,0,
  0,0,2,0,0,0,41,1,3,0,2,0,0,0,1,0,0,0,61,1,
  3,0,1,0,0,0,2,0,0,0,83,1,3,0,3,0,0,0,20,3,
  0,0,148,3,0,0,72,0,0,0,1,0,0,0,72,0,0,0,1,0,
  0,0,8,0,8,0,8,0,1,0,1,0,1,0,80,97,103,101,32,49,
  0,128,0,31,230,176,184,0,27,5,7,65,96,224,8,76,24,49,6,132,
  66,162,48,232,96,1,190,93,137,194,225,177,168,124,46,53,18,134,71,64,
  11,242,132,130,55,25,135,201,226,16,200,84,164,0,159,33,200,35,242,176,
  116,118,51,38,145,31,198,179,121,164,182,89,61,149,131,101,197,241,68,154,
  101,8,155,79,230,116,40,48,0,126,26,158,74,169,146,170,164,136,63,30,
  168,207,169,114,136,168,0,1,71,165,82,40,53,24,236,4,20,0,254,0,
  4,0,1,0,0,0,2,0,0,0,0,1,3,0,1,0,0,0,12,0,
  0,0,1,1,3,0,1,0,0,0,9,0,0,0,2,1,3,0,3,0,
  0,0,154,4,0,0,3,1,3,0,1,0,0,0,5,0,0,0,6,1,
  3,0,1,0,0,0,2,0,0,0,10,1,3,0,1,0,0,0,1,0,
  0,0,17,1,4,0,1,0,0,0,33,3,0,0,18,1,3,0,1,0,
  0,0,1,0,0,0,21,1,3,0,1,0,0,0,3,0,0,0,22,1,
  3,0,1,0,0,0,227,0,0,0,23,1,4,0,1,0,0,0,115,0,
  0,0,26,1,5,0,1,0,0,0,138,4,0,0,27,1,5,0,1,0,
  0,0,146,4,0,0,28,1,3,0,1,0,0,0,1,0,0,0,29,1,
  2,0,7,0,0,0,166,4,0,0,40,1,3,0,1,0,0,0,2,0,
  0,0,41,1,3,0,2,0,0,0,2,0,0,0,61,1,3,0,1,0,
  0,0,2,0,0,0,83,1,3,0,3,0,0,0,160,4,0,0,0,0,
  0,0,72,0,0,0,1,0,0,0,72,0,0,0,1,0,0,0,8,0,
  8,0,8,0,1,0,1,0,1,0,80,97,103,101,32,50,0
};
static const unsigned KAT_TIF_MULTI_len = 1197;

static unsigned checksumDIB(FIBITMAP *dib) {
    unsigned w = FreeImage_GetWidth(dib), h = FreeImage_GetHeight(dib);
    unsigned pitch = FreeImage_GetPitch(dib);
    unsigned bpp = FreeImage_GetBPP(dib);
    unsigned bytespp = bpp / 8;
    unsigned sum = 2166136261u; // FNV-1a-ish rolling sum, deterministic across runs
    const BYTE *bits = FreeImage_GetBits(dib);
    for (unsigned y = 0; y < h; y++) {
        const BYTE *scan = bits + (size_t)y * pitch;
        for (unsigned x = 0; x < w * bytespp; x++) {
            sum ^= scan[x];
            sum *= 16777619u;
        }
    }
    return sum;
}

int main() {
    FreeImage_Initialise();
    int ok = 1;

    // ---- Probe 1: single-image PNG decode via FreeImage_LoadFromMemory ----
    unsigned w1 = 0, h1 = 0, bpp1 = 0, cksum1 = 0;
    {
        FIMEMORY *mem = FreeImage_OpenMemory((BYTE *)KAT_PNG, KAT_PNG_len);
        FREE_IMAGE_FORMAT fif = FreeImage_GetFileTypeFromMemory(mem, KAT_PNG_len);
        FIBITMAP *dib = (fif != FIF_UNKNOWN) ? FreeImage_LoadFromMemory(fif, mem, 0) : nullptr;
        if (dib) {
            w1 = FreeImage_GetWidth(dib);
            h1 = FreeImage_GetHeight(dib);
            bpp1 = FreeImage_GetBPP(dib);
            cksum1 = checksumDIB(dib);
            FreeImage_Unload(dib);
        }
        FreeImage_CloseMemory(mem);
    }
    if (w1 != 12 || h1 != 9 || bpp1 != 24 || cksum1 != 0xc415033du) ok = 0;

    // ---- Probe 2: multi-page TIFF decode via FreeImage_LoadMultiBitmapFromMemory ----
    int pages = 0;
    unsigned w2 = 0, h2 = 0;
    {
        FIMEMORY *mem = FreeImage_OpenMemory((BYTE *)KAT_TIF_MULTI, KAT_TIF_MULTI_len);
        FIMULTIBITMAP *mb = FreeImage_LoadMultiBitmapFromMemory(FIF_TIFF, mem, 0);
        if (mb) {
            pages = FreeImage_GetPageCount(mb);
            if (pages > 0) {
                FIBITMAP *page0 = FreeImage_LockPage(mb, 0);
                if (page0) {
                    w2 = FreeImage_GetWidth(page0);
                    h2 = FreeImage_GetHeight(page0);
                    FreeImage_UnlockPage(mb, page0, FALSE);
                }
            }
            FreeImage_CloseMultiBitmap(mb);
        }
        FreeImage_CloseMemory(mem);
    }
    if (pages != 3 || w2 != 12 || h2 != 9) ok = 0;

    printf("KAT_RESULT png_w=%u png_h=%u png_bpp=%u png_checksum=0x%08x tif_pages=%d tif_w=%u tif_h=%u\n",
           w1, h1, bpp1, cksum1, pages, w2, h2);

    FreeImage_DeInitialise();
    if (!ok) {
        printf("KAT_FAIL\n");
        return 1;
    }
    printf("KAT_OK\n");
    return 0;
}
