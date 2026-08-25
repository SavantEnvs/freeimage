#!/usr/bin/env bash
#
# mayhem/build.sh -- build FreeImage (Source/, vendored LibJPEG/LibPNG/LibTIFF4/ZLib/
# LibOpenJPEG/OpenEXR/LibRawLite/LibWebP/LibJXR) plus:
#   - two libFuzzer harnesses (in-memory decode entry points, no file I/O)
#   - their standalone (non-fuzzer) reproducers
#   - a clean, un-sanitized "oracle" build of the library + a small KAT probe that decodes fixed
#     embedded bytes and asserts exact values -- this is what mayhem/test.sh runs.
#
# FreeImage's own upstream Makefile.gnu (Makefile.srcs) is the real build recipe; we drive it
# with clang/clang++ and our own flags rather than editing it (additive-only).
set -euo pipefail

# clang rejects SOURCE_DATE_EPOCH='' (empty) -- must be unset or a valid integer.
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

# Build knobs from the ENV, overridable. SANITIZER_FLAGS uses `=` (not `:=`) so an explicit empty
# value (--build-arg SANITIZER_FLAGS=) is honored -> no-sanitizer fuzz build (natural crash).
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer -g}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS

cd "$SRC"

# Upstream's own include path list (Makefile.srcs' $(INCLUDE)); hardcoded here since we pin to a
# fixed upstream commit and this is an additive build script, not an edit to the Makefile.
INC="-I. -ISource -ISource/Metadata -ISource/FreeImageToolkit -ISource/LibJPEG -ISource/LibPNG \
-ISource/LibTIFF4 -ISource/ZLib -ISource/LibOpenJPEG -ISource/OpenEXR -ISource/OpenEXR/Half \
-ISource/OpenEXR/Iex -ISource/OpenEXR/IlmImf -ISource/OpenEXR/IlmThread -ISource/OpenEXR/Imath \
-ISource/OpenEXR/IexMath -ISource/LibRawLite -ISource/LibRawLite/dcraw -ISource/LibRawLite/internal \
-ISource/LibRawLite/libraw -ISource/LibRawLite/src -ISource/LibWebP -ISource/LibJXR \
-ISource/LibJXR/common/include -ISource/LibJXR/image/sys -ISource/LibJXR/jxrgluelib"

# clang-19 defaults to a much stricter mode than the gcc this codebase was written against:
#   - throw(...) dynamic exception specs (OpenEXR/Imath headers) need pre-C++17.
#   - a lot of the vendored 1990s/2000s C (zlib's gz*.c, LibJXR's glue code) calls POSIX/CRT
#     functions (close(), wcslen()) without the right header in scope, and clang now HARD ERRORS
#     on implicit function declarations (used to be a warning) -- so those TUs need the check
#     relaxed. This is a portability/legacy-C compatibility flag, NOT a sanitizer relaxation: it
#     does not touch ASan/UBSan and applies identically to both the sanitized and oracle builds.
CXXSTD="-std=gnu++14"
LEGACY_C_COMPAT="-Wno-implicit-function-declaration -Wno-implicit-int"
DEFS="-DOPJ_STATIC -DNO_LCMS -DDISABLE_PERF_MEASUREMENT -D__ANSI__"

# ---------------------------------------------------------------------------------------------
# 1) ORACLE build: the project's NORMAL flags, no sanitizer, no -gdwarf-3 -- an honest oracle.
#    Built FIRST into the shared Source/ object tree, then stashed + `make clean`d so the
#    sanitized build below starts from clean objects (Makefile.gnu has no separate objdir knob,
#    so we sequence the two builds rather than editing the Makefile to add one).
# ---------------------------------------------------------------------------------------------
make -f Makefile.gnu clean >/dev/null 2>&1 || true
make -f Makefile.gnu -j"$MAYHEM_JOBS" CC="$CC" CXX="$CXX" \
    CFLAGS="-O2 -fPIC -fexceptions -fvisibility=hidden $LEGACY_C_COMPAT $DEFS $INC" \
    CXXFLAGS="-O2 -fPIC -fexceptions -fvisibility=hidden -Wno-ctor-dtor-privacy $CXXSTD -D__ANSI__ $INC"
cp libfreeimage.a /tmp/libfreeimage.oracle.a
make -f Makefile.gnu clean >/dev/null 2>&1

# ---------------------------------------------------------------------------------------------
# 2) SANITIZED build: $SANITIZER_FLAGS + $DEBUG_FLAGS + -fsanitize=fuzzer-no-link UNCONDITIONALLY
#    (even when $SANITIZER_FLAGS is empty) so the FUZZED LIBRARY CODE carries SanCov coverage
#    counters, not just the thin harness TU -- otherwise Mayhem records ~0 edges despite running
#    millions of execs.
# ---------------------------------------------------------------------------------------------
COVFLAGS="-fsanitize=fuzzer-no-link"
make -f Makefile.gnu -j"$MAYHEM_JOBS" CC="$CC" CXX="$CXX" \
    CFLAGS="$SANITIZER_FLAGS $COVFLAGS $DEBUG_FLAGS -fPIC -fexceptions -fvisibility=hidden $LEGACY_C_COMPAT $DEFS $INC" \
    CXXFLAGS="$SANITIZER_FLAGS $COVFLAGS $DEBUG_FLAGS -fPIC -fexceptions -fvisibility=hidden -Wno-ctor-dtor-privacy $CXXSTD -D__ANSI__ $INC"
cp libfreeimage.a /tmp/libfreeimage.san.a

# ---------------------------------------------------------------------------------------------
# 3) Harnesses: stage the non-compiling `.src` sources as real .cpp files (so they're never
#    picked up by any ordinary build glob), then compile each TWICE -- once against the fuzzing
#    engine (the Mayhem target), once against $STANDALONE_FUZZ_MAIN (a run-once reproducer, no
#    libFuzzer runtime). Both link the SANITIZED library.
# ---------------------------------------------------------------------------------------------
STAGE="$SRC/mayhem-build"
mkdir -p "$STAGE"
cp "$SRC/mayhem/load_from_memory_fuzzer.cpp.src"  "$STAGE/load_from_memory_fuzzer.cpp"
cp "$SRC/mayhem/fuzz_loadmultibitmap.cpp.src"      "$STAGE/fuzz_loadmultibitmap.cpp"

# Standalone driver is a C file; compile once with $CC so its LLVMFuzzerTestOneInput reference
# keeps C linkage (clang++ would mangle it and miss the harness's extern "C" definition).
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o /tmp/standalone_main.o

# `load_from_memory_fuzzer` is named to match OSS-Fuzz's own project/fuzzer name for FreeImage
# (google/oss-fuzz projects/freeimage/load_from_memory_fuzzer.cc, §6.2 item 12 parity) -- our
# implementation is a strict superset of theirs (they gate on FIF_BMP only; we exercise every
# format FreeImage can sniff+decode).
for t in load_from_memory_fuzzer fuzz_loadmultibitmap; do
    $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $CXXSTD -ISource \
        "$STAGE/$t.cpp" $LIB_FUZZING_ENGINE /tmp/libfreeimage.san.a -lm \
        -o "/mayhem/$t"

    $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $CXXSTD -ISource \
        "$STAGE/$t.cpp" /tmp/standalone_main.o /tmp/libfreeimage.san.a -lm \
        -o "/mayhem/$t-standalone"
done

# ---------------------------------------------------------------------------------------------
# 4) KAT probe (the mayhem/test.sh oracle): normal flags, the CLEAN oracle library. Dynamically
#    linked by default (no cgo-style trick needed, unlike Go) -- assert that explicitly so a
#    regression (e.g. an accidental -static) fails the BUILD, not silently weakens the oracle.
# ---------------------------------------------------------------------------------------------
$CXX -O2 $CXXSTD -ISource "$SRC/mayhem/kat/kat_probe.cpp" /tmp/libfreeimage.oracle.a -lm \
    -o /mayhem/kat_probe

file /mayhem/kat_probe | grep -q 'dynamically linked' \
    || { echo "FATAL: /mayhem/kat_probe is not dynamically linked -- oracle would survive sabotage" >&2; exit 1; }

echo "build.sh: OK -- targets: fuzz_loadfrommemory fuzz_loadmultibitmap; oracle: kat_probe"
