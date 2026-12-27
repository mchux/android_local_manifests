#!/usr/bin/env bash
#
# apply-patches.sh - apply the Android 17 (A17) system-layer patches from this
# repository onto an already-synced AOSP/LineageOS/Evolution-X tree.
#
# Usage:
#   ./apply-patches.sh --target pista|equuleus|all [--tree <ANDROID_ROOT>] [--dry-run]
#
# Defaults:
#   --tree  $ANDROID_BUILD_TOP, else the current working directory
#   --target equuleus
#
# Every patch is checked with `git apply --check` before it is applied, so the
# script is safe to re-run: patches that are already applied are reported and
# skipped instead of failing the run.
#
# This script never modifies the device trees that are published to GitHub;
# their changes live in the manifests (pista.xml / equuleus.xml). It only
# applies the patches that cannot be carried by a single git repository.

set -o errexit
set -o nounset
set -o pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

TARGET="equuleus"
TREE="${ANDROID_BUILD_TOP:-$(pwd)}"
DRY_RUN=0

usage() {
    sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
    exit "${1:-0}"
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --target)
            TARGET="${2:-}"
            shift 2
            ;;
        --target=*)
            TARGET="${1#*=}"
            shift
            ;;
        --tree)
            TREE="${2:-}"
            shift 2
            ;;
        --tree=*)
            TREE="${1#*=}"
            shift
            ;;
        --dry-run)
            DRY_RUN=1
            shift
            ;;
        -h|--help)
            usage 0
            ;;
        *)
            echo "error: unknown argument: $1" >&2
            usage 1
            ;;
    esac
done

case "$TARGET" in
    pista|equuleus|all) ;;
    *)
        echo "error: --target must be one of: pista, equuleus, all" >&2
        exit 1
        ;;
esac

if [ ! -d "$TREE" ]; then
    echo "error: source tree not found: $TREE" >&2
    exit 1
fi

TREE="$(cd -- "$TREE" && pwd)"

APPLIED=0
SKIPPED=0
FAILED=0

# apply_patch <relative-project-path> <patch-file>
apply_patch() {
    local project="$1"
    local patch="$2"
    local patch_name
    patch_name="$(basename "$patch")"

    if [ ! -d "$TREE/$project" ]; then
        echo "SKIP  $project - not present in $TREE"
        SKIPPED=$((SKIPPED + 1))
        return 0
    fi

    if [ ! -f "$patch" ]; then
        echo "FAIL  $patch_name - patch file missing"
        FAILED=$((FAILED + 1))
        return 0
    fi

    if git -C "$TREE/$project" apply --check --reverse "$patch" >/dev/null 2>&1; then
        echo "SKIP  $project - $patch_name already applied"
        SKIPPED=$((SKIPPED + 1))
        return 0
    fi

    if ! git -C "$TREE/$project" apply --check "$patch" >/dev/null 2>&1; then
        echo "FAIL  $project - $patch_name does not apply cleanly"
        git -C "$TREE/$project" apply --check "$patch" || true
        FAILED=$((FAILED + 1))
        return 0
    fi

    if [ "$DRY_RUN" -eq 1 ]; then
        echo "WOULD $project - $patch_name"
        APPLIED=$((APPLIED + 1))
        return 0
    fi

    if git -C "$TREE/$project" apply "$patch"; then
        echo "OK    $project - $patch_name"
        APPLIED=$((APPLIED + 1))
    else
        echo "FAIL  $project - $patch_name (git apply failed)"
        FAILED=$((FAILED + 1))
    fi
}

apply_equuleus() {
    local dir="$SCRIPT_DIR/patches/equuleus"
    echo "== equuleus: device-specific patches"
    apply_patch "frameworks/av" "$dir/0001-frameworks_av-audiotrack-shim.patch"
    apply_patch "system/media" "$dir/0001-system_media-audio_route-legacy-ctl-values.patch"
    apply_patch "hardware/lineage/compat" "$dir/0001-hardware_lineage_compat-libwfdservice-shim.patch"
}

apply_common() {
    local dir="$SCRIPT_DIR/patches/common"
    echo "== common: Android 17 platform patches"
    apply_patch "frameworks/base" "$dir/0001-frameworks_base-phantom-process-fix.patch"
    apply_patch "packages/services/OmniJaws" "$dir/0001-omnijaws-missing-strings.patch"
    apply_patch "vendor/lineage" "$dir/0001-vendor_lineage-disable-system-triggered-profiling.patch"
}

echo "tree   : $TREE"
echo "target : $TARGET"
[ "$DRY_RUN" -eq 1 ] && echo "mode   : dry-run"
echo

case "$TARGET" in
    equuleus)
        apply_equuleus
        apply_common
        ;;
    pista)
        # pista relies on the common platform patches only; its device-side
        # changes ship through the pista device tree (see pista.xml).
        apply_common
        ;;
    all)
        apply_equuleus
        apply_common
        ;;
esac

echo
echo "summary: applied=$APPLIED skipped=$SKIPPED failed=$FAILED"
[ "$FAILED" -eq 0 ] || exit 1
