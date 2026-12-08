#!/usr/bin/env bash
###############################################################################
# test_cache_cleaner.sh
#
# Unit-style tests for cache-cleaner.sh using a temporary sandbox.
#
# Runs:
#   * exclusion is respected (protected paths never listed)
#   * dry-run reports would-be-freed size > 0 when old files exist
#   --execute actually removes old files
#   * files younger than threshold are kept
###############################################################################
set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/cache-cleaner.sh"
PASS=0
FAIL=0

ok()   { echo "PASS: $*"; PASS=$((PASS+1)); }
fail() { echo "FAIL: $*"; FAIL=$((FAIL+1)); }

# --- sandbox setup -----------------------------------------------------------
SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT

# Mirror real cache dir templates under the sandbox
mkdir -p "$SANDBOX/.cache/old" "$SANDBOX/.cache/new" "$SANDBOX/work"

# old file (mtime > 30 days) under .cache -> candidate
echo "old" > "$SANDBOX/.cache/old/oldfile.bin"
touch -d "40 days ago" "$SANDBOX/.cache/old/oldfile.bin"

# new file (mtime < 30 days) under .cache -> candidate but kept
echo "new" > "$SANDBOX/.cache/new/newfile.bin"
touch -d "1 day ago" "$SANDBOX/.cache/new/newfile.bin"

# protected file (work is excluded) even though old
echo "keepme" > "$SANDBOX/work/keep.bin"
touch -d "40 days ago" "$SANDBOX/work/keep.bin"

# --- test 1: exclusion list --------------------------------------------------
OUT="$("$SCRIPT" --root "$SANDBOX" --days 30 2>&1 || true)"
if echo "$OUT" | grep -q "$SANDBOX/work"; then
    fail "exclusion: protected path appeared in output"
else
    ok "exclusion: protected path not in output"
fi

# --- test 2: dry-run reports would-be-freed > 0 ------------------------------
if echo "$OUT" | grep -qi "would free"; then
    ok "dry-run: reports would-be-freed size"
else
    fail "dry-run: no 'would free' message found"
fi

# --- test 3: --execute removes old files ------------------------------------
OUT_EXEC="$("$SCRIPT" --root "$SANDBOX" --days 30 --execute 2>&1 || true)"
if [[ -e "$SANDBOX/.cache/old/oldfile.bin" ]]; then
    fail "execute: old file still exists after --execute"
else
    ok "execute: old file removed"
fi

# --- test 4: --execute keeps new files --------------------------------------
if [[ -e "$SANDBOX/.cache/new/newfile.bin" ]]; then
    ok "execute: new file kept"
else
    fail "execute: new file was incorrectly removed"
fi

# --- test 5: --execute keeps protected files --------------------------------
if [[ -e "$SANDBOX/work/keep.bin" ]]; then
    ok "execute: protected file kept"
else
    fail "execute: protected file was removed"
fi

# --- summary ----------------------------------------------------------------
echo
echo "Results: $PASS passed, $FAIL failed"
if [[ $FAIL -gt 0 ]]; then
    exit 1
fi
exit 0
