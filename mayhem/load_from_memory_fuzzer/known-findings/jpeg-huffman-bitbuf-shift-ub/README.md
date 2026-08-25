# UBSan: signed left-shift overflow in LibJPEG's Huffman bit-buffer fill

**Target:** `fuzz_loadfrommemory` (also reproduces via `fuzz_loadfrommemory-standalone`)
**Trigger:** `reproducer.jpg` -- a plain 12x9 24bpp baseline JPEG produced by FreeImage's *own*
`FreeImage_SaveToMemory(FIF_JPEG, ...)` (not hand-corrupted). Round-tripping this file straight
back through `FreeImage_LoadFromMemory` crashes under UBSan.

## Why this file, not testsuite/

Every input under `mayhem/<target>/testsuite/` is replayed on **every** Mayhem run, including the
single-process `-runs=5` sanity probe that starts a run (see the net-new worker brief §"A HANGING
SEED IN testsuite/ BREAKS EVERY RUN"). A seed that ABORTS the process is exactly as fatal to that
probe as a seed that hangs -- libFuzzer's default single-process mode exits on the first crash, so
this file would deterministically zero out every run's `tests_run`/`edges_covered`. It is kept here
as a reproducer instead.

## Cause

`Source/LibJPEG/jdhuff.c`, `jpeg_fill_bit_buffer()`:

```c
get_buffer = (get_buffer << 8) | c;   // jdhuff.c:528 (this file's line 530 in the crash frame
                                       // is the same statement after macro/inlining offsets)
```

`get_buffer` is declared as `bit_buf_type`, a **signed** `long` (see `jdhuff.c` / `jdhuff.h`). Once
enough bytes have been folded in that the top bits of `get_buffer` are already set, the next
`<< 8` shifts a value whose result no longer fits in the signed 64-bit range -- undefined behavior
per C (and diagnosed fatally here because the base image sets `-fno-sanitize-recover=all`, i.e.
ASan/UBSan HALT rather than continue). This is a real, longstanding class of bug in this exact
libjpeg-derived bit-reader (using a signed accumulator for a left-shifted bit buffer); it is not an
artifact of the harness -- `fuzz_loadfrommemory-standalone` reproduces it identically, and the
input is a completely ordinary small JPEG, not a hand-crafted malformed one.

## Impact

Denial of service (process abort) on essentially any JPEG decode through this vendored LibJPEG,
once enough Huffman-coded MCUs have been read to set the buffer's high bits -- i.e. this is not
limited to tiny images, the 12x9 reproducer just happens to hit it almost immediately.

## Upstream fix sketch

Declare `get_buffer` (`bit_buf_type`) as `unsigned long` (or explicitly mask/cast the shifted value
to an unsigned type before combining), matching how modern independent-jpeg-group libjpeg avoids
this exact UB. Not fixed here -- fixing it would mean editing a vendored upstream source file,
which breaks this integration's additive-only invariant (see the net-new worker brief on
build-time shadow-copy patching for a sanctioned way to do this if ever needed).

## Reproduce

```
docker run --rm <commit-image> /mayhem/fuzz_loadfrommemory-standalone <(cat) < reproducer.jpg
# or, mounted:
/mayhem/fuzz_loadfrommemory-standalone reproducer.jpg
```

Output:
```
Source/LibJPEG/jdhuff.c:530:32: runtime error: left shift of 49437311186697979 by 8 places cannot be represented in type 'bit_buf_type' (aka 'long')
SUMMARY: UndefinedBehaviorSanitizer: undefined-behavior Source/LibJPEG/jdhuff.c:530:32
```
