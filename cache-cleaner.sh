#!/usr/bin/env bash
###############################################################################
# cache-cleaner.sh
#
# Routinely clears old caches to free disk space.
#
# Features:
#   * Dry-run mode (default) — shows what *would* be removed without deleting
#   * Age threshold — only removes files older than N days
#   * Exclusion list — protects folders you want to keep (work, Meta, pipx, …)
#   * Reports total space freed
#
# Usage:
#   ./cache-cleaner.sh              # dry-run (safe, nothing deleted)
#   ./cache-cleaner.sh --execute    # actually delete
#   ./cache-cleaner.sh --days 7     # only files older than 7 days
#   ./cache-cleaner.sh --execute --days 7
###############################################################################
set -euo pipefail

# ---------------------------- configuration ------------------------------- #

# Root to scan (default: $HOME) — resolved after arg parsing
SCAN_ROOT=""

# Default age threshold in days. Files/folders older than this are candidates.
DAYS="${DAYS:-30}"

# Cache directory templates (relative to SCAN_ROOT). Expanded after arg parsing.
CACHE_DIR_TEMPLATES=(
    ".cache"
    ".local/share/Trash"
    ".local/share/pip"
    ".local/share/uv"
    ".local/share/flatpak/repo"
    ".npm"
    ".yarn"
    ".pnpm"
    ".cargo"
    ".go"
)

# Specific cache sub-folders known to be safe to clear (relative to SCAN_ROOT)
SAFE_SUBDIR_TEMPLATES=(
    ".cache/uv"
    ".cache/go-build"
    ".cache/yarn"
    ".cache/ms-playwright"
    ".cache/opencode"
    ".cache/pip"
    ".cache/puppeteer"
    ".cache/BraveSoftware"
    ".cache/node"
)

# Exclusions — these will NEVER be touched (path prefixes under SCAN_ROOT)
EXCLUDE_TEMPLATES=(
    "work"
    "Meta"
    ".local/share/pipx"
)

# ----------------------------------- helpers ----------------------------------- #

EXECUTE=0
VERBOSE=0
TOTAL_FREED=0

usage() {
    cat <<EOF
Usage: $0 [options]

Options:
  --execute      Actually delete files (default is dry-run)
  --days N       Only consider files older than N days (default: $DAYS)
  --root PATH    Root directory to scan (default: \$HOME)
  -v             Verbose output
  -h             Show this help

Examples:
  $0                      # dry-run, 30-day threshold
  $0 --execute            # actually delete
  $0 --execute --days 7   # delete files older than 7 days
EOF
    exit 0
}

log() {
    if [[ $VERBOSE -eq 1 ]]; then
        echo "[cache-cleaner] $*"
    fi
}

is_excluded() {
    local path="$1"
    local ex
    for ex in "${EXCLUDE[@]}"; do
        ex="${ex%/}"
        if [[ "$path" == "$ex" || "$path" == "$ex/"* ]]; then
            return 0
        fi
    done
    return 1
}

human_size() {
    numfmt --to=iec --suffix=B "$1" 2>/dev/null || echo "$1 B"
}

# ----------------------------------- main ----------------------------------- #

while [[ $# -gt 0 ]]; do
    case "$1" in
        --execute) EXECUTE=1; shift ;;
        --days)    DAYS="$2"; shift 2 ;;
        --root)    SCAN_ROOT="$2"; shift 2 ;;
        -v)        VERBOSE=1; shift ;;
        -h|--help) usage ;;
        *)         echo "Unknown option: $1" >&2; usage ;;
    esac
done

# Default scan root
SCAN_ROOT="${SCAN_ROOT:-$HOME}"

# Expand path templates using the resolved SCAN_ROOT
mapfile -t CACHE_DIRS < <(printf '%s\n' "${CACHE_DIR_TEMPLATES[@]}" | sed "s|^|${SCAN_ROOT}/|")
mapfile -t SAFE_SUBDIRS < <(printf '%s\n' "${SAFE_SUBDIR_TEMPLATES[@]}" | sed "s|^|${SCAN_ROOT}/|")
mapfile -t EXCLUDE < <(printf '%s\n' "${EXCLUDE_TEMPLATES[@]}" | sed "s|^|${SCAN_ROOT}/|")

if [[ $EXECUTE -eq 0 ]]; then
    echo "=== DRY-RUN MODE (nothing will be deleted) ==="
    echo "Add --execute to actually remove files."
    echo
fi

echo "Age threshold: files older than $DAYS days"
echo "Scan root:     $SCAN_ROOT"
echo

# Build list of candidate paths
declare -a CANDIDATES=()

# Add explicit cache directories
for d in "${CACHE_DIRS[@]}"; do
    if [[ -d "$d" ]]; then
        if is_excluded "$d"; then
            log "SKIP (excluded): $d"
        else
            CANDIDATES+=("$d")
        fi
    fi
done

# Add specific safe sub-directories (even if parent not in CACHE_DIRS)
for d in "${SAFE_SUBDIRS[@]}"; do
    if [[ -d "$d" ]]; then
        if is_excluded "$d"; then
            log "SKIP (excluded): $d"
        else
            skip=0
            for c in "${CANDIDATES[@]}"; do
                if [[ "$c" == "$d" ]]; then skip=1; break; fi
            done
            [[ $skip -eq 0 ]] && CANDIDATES+=("$d")
        fi
    fi
done

echo "Found ${#CANDIDATES[@]} cache location(s):"
for c in "${CANDIDATES[@]}"; do echo "  - $c"; done
echo

# Process each candidate
for target in "${CANDIDATES[@]}"; do
    if [[ ! -e "$target" ]]; then continue; fi

    # Compute size before (actual disk usage)
    before=$(du -sb "$target" 2>/dev/null | cut -f1 || echo 0)

    # Build list of old files (older than DAYS)
    mapfile -t OLD_FILES < <(find "$target" -type f -mtime "+$DAYS" -print 2>/dev/null || true)

    if [[ ${#OLD_FILES[@]} -gt 0 && "${OLD_FILES[0]}" != "" ]]; then
        # Compute total size of old files efficiently via find -printf + awk
        old_size=$(find "$target" -type f -mtime "+$DAYS" -printf '%s\n' 2>/dev/null | awk '{s+=$1} END {print s+0}')

        if [[ $EXECUTE -eq 1 ]]; then
            # Actually delete the old files, then prune empty dirs
            printf '%s\0' "${OLD_FILES[@]}" | xargs -0 rm -f 2>/dev/null || true
            find "$target" -type d -empty -delete 2>/dev/null || true
        else
            # Dry-run: list what would be removed (limit output to avoid spam)
            echo "Would remove from $target (older than $DAYS days):"
            count=0
            for f in "${OLD_FILES[@]}"; do
                echo "    $f"
                count=$((count + 1))
                if [[ $count -ge 25 ]]; then
                    echo "    ... and $(( ${#OLD_FILES[@]} - count )) more files"
                    break
                fi
            done
        fi
    else
        old_size=0
    fi

    after=$(du -sb "$target" 2>/dev/null | cut -f1 || echo 0)
    freed=$(( before - after ))
    # In dry-run, use estimated old_size instead of actual delta (which is 0)
    if [[ $EXECUTE -eq 0 ]]; then
        freed=$old_size
    fi
    TOTAL_FREED=$(( TOTAL_FREED + freed ))

    if [[ $freed -gt 0 ]]; then
        echo "$target: $([[ $EXECUTE -eq 1 ]] && echo "freed" || echo "would free") $(human_size "$freed")"
    else
        echo "$target: no change"
    fi
done

echo
echo "========================================="
echo "Total would-be-freed: $(human_size "$TOTAL_FREED")"
if [[ $EXECUTE -eq 0 ]]; then
    echo "Re-run with --execute to actually delete."
fi
echo "========================================="
