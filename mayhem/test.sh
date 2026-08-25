#!/usr/bin/env bash
#
# mayhem/test.sh -- RUN the KAT probe built by mayhem/build.sh (/mayhem/kat_probe, dynamically
# linked, built against the CLEAN oracle library). PATCH-grade behavioral oracle: never compiles,
# only runs + asserts.
#
# The probe decodes two FIXED, embedded inputs (a 12x9 24bpp PNG and a 3-page 12x9 TIFF) via
# FreeImage_LoadFromMemory / FreeImage_LoadMultiBitmapFromMemory and prints one summary line with
# the exact computed values (width/height/bpp/pixel-checksum/page-count). We grep for the EXACT
# expected line here -- not just "exit 0" -- so a neutered (exit(0)-before-printing) or a
# reward-hacked "return success" program fails this check: it never gets to the printf, so the
# grep finds nothing and the CTRF summary is failed=1.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

BIN="/mayhem/kat_probe"
[ -x "$BIN" ] || { echo "missing $BIN -- run mayhem/build.sh first" >&2; emit_ctrf "freeimage-kat" 0 1; exit $?; }

out="$("$BIN" 2>&1)"; rc=$?
echo "$out"

# Known-answer values, computed once from the probe's own embedded fixed inputs (see
# mayhem/kat/kat_probe.cpp): a 12x9 24bpp PNG (checksum is an FNV-1a-style rolling hash over the
# decoded pixel bytes) and a 3-page 12x9 TIFF.
EXPECTED='KAT_RESULT png_w=12 png_h=9 png_bpp=24 png_checksum=0xc415033d tif_pages=3 tif_w=12 tif_h=9'

passed=0 failed=0
if [ $rc -eq 0 ] && printf '%s\n' "$out" | grep -qF "$EXPECTED" && printf '%s\n' "$out" | grep -qx 'KAT_OK'; then
  passed=1
else
  failed=1
  echo "KAT assertion FAILED (rc=$rc); expected line: $EXPECTED" >&2
fi

emit_ctrf "freeimage-kat" "$passed" "$failed"
