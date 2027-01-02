#!/bin/sh
# scripts/release.sh - build every file of a release.
#
# Usage:
#   make package                    from the root of the project
#   make package ARGS=--snapshot    try it: no tag, uncommitted changes
#
# Nothing to edit here: the name, the version and the targets come from
# config.mk. PACKAGE_FILES, in config.mk, adds files to the archives.
#
# Before, for version X.Y.Z:
#   1. set VERSION in config.mk and write the CHANGELOG.md section
#   2. commit, then: git tag -a vX.Y.Z -m "Release X.Y.Z"
#
# Result, in <RELEASE_DIR>/vX.Y.Z/:
#   <name>-X.Y.Z.tar.gz            sources, submodules included
#   <name>-X.Y.Z-<target>.tar.gz   one per target of TARGETS, with every
#                                  product: bin/ or lib/,
#                                  include/, LICENSE, README, CHANGELOG
#   SHA256SUMS
#
# Everything is compiled again, in a new directory of <BUILD_DIR> that
# `make clean` removes. This script deletes nothing and pushes nothing.

set -eu

die() { echo "release: $*" >&2; exit 1; }
say() { printf '\n==> %s\n' "$*"; }

[ -f config.mk ] || die "run it from the root of the project"

SNAPSHOT=
case "${1:-}" in
    '') ;;
    --snapshot) SNAPSHOT=1 ;;
    *) die "usage: $0 [--snapshot]" ;;
esac

MAKE=${MAKE:-make}
# Run by make: it already chose the number of jobs.
JOBS=
[ -n "${MAKEFLAGS:-}" ] || JOBS=-j$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)

# Value of a variable of the makefiles.
get() { var=$1; shift; $MAKE -s --no-print-directory "print-$var" "$@"; }

NAME=$(get PROJECT_NAME)
VERSION=$(get VERSION)
TARGETS=$(get VERIFIED)
RELEASE_DIR=$(get RELEASE_DIR)
BUILD_DIR=$(get BUILD_DIR)
TAG=v$VERSION

# ----- Checks -----

echo "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$' \
    || die "VERSION must look like X.Y.Z (got '$VERSION')"
[ -n "$TARGETS" ] || die "no target in TARGETS"

if [ -z "$SNAPSHOT" ]; then
    [ -z "$(git status --porcelain)" ] \
        || die "uncommitted changes (see git status)"
    commit=$(git rev-parse -q --verify "refs/tags/$TAG^{commit}") \
        || die "no tag $TAG: git tag -a $TAG -m 'Release $VERSION'"
    [ "$commit" = "$(git rev-parse HEAD)" ] \
        || die "$TAG is not the current commit"
    grep -qF "## [$VERSION]" CHANGELOG.md 2>/dev/null \
        || echo "warning: no section [$VERSION] in CHANGELOG.md" >&2
    OUT=$RELEASE_DIR/$TAG
else
    echo "snapshot: the source archive is the last commit, without your changes"
    OUT=$RELEASE_DIR/$TAG-snapshot-$(date '+%Y%m%d-%H%M%S')
fi
[ ! -e "$OUT" ] || die "$OUT already exists, remove it to build it again"

# ----- Build -----

# Filled here, moved to $OUT at the end: never a half-made release.
mkdir -p "$BUILD_DIR"
WORK=$(cd "$BUILD_DIR" && mktemp -d "$PWD/package.XXXXXX")
mkdir "$WORK/out"

# Keep the name of the local user out of the archives, if tar can.
OWNER='--owner=0 --group=0 --numeric-owner'
# shellcheck disable=SC2086
tar $OWNER -cf /dev/null Makefile 2>/dev/null || OWNER=

# pack <directory of $WORK>
pack() {
    # shellcheck disable=SC2086
    (cd "$WORK" && tar $OWNER -cf "$1.tar" "$1" && gzip -n9 "$1.tar")
    mv "$WORK/$1.tar.gz" "$WORK/out/"
}

for target in $TARGETS; do
    say "$target"
    variant=$(get VARIANT TARGET="$target")
    pkg=$NAME-$VERSION-$target${variant:+-$variant}
    # shellcheck disable=SC2086
    $MAKE --no-print-directory $JOBS stage TARGET="$target" MODE=release ONLY=all \
        BUILD_DIR="$WORK/build" STAGE="$WORK/$pkg"
    pack "$pkg"
done

# After the builds: they pulled the submodules that were missing.
say "sources"
src=$NAME-$VERSION
mkdir "$WORK/$src"
git archive -o "$WORK/src.tar" HEAD
tar -xf "$WORK/src.tar" -C "$WORK/$src"
git submodule status --recursive > "$WORK/submodules"
while read -r commit path _; do
    case "$commit" in
        -*) echo "skipped: $path (not pulled)"; continue ;;
    esac
    mkdir -p "$WORK/$src/$path"
    git -C "$path" archive -o "$WORK/src.tar" HEAD
    tar -xf "$WORK/src.tar" -C "$WORK/$src/$path"
    echo "with $path"
done < "$WORK/submodules"
pack "$src"

# ----- Checksums -----

(
    cd "$WORK/out"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum -- *.tar.gz > SHA256SUMS
    else
        shasum -a 256 -- *.tar.gz > SHA256SUMS
    fi
)
mkdir -p "$RELEASE_DIR"
mv "$WORK/out" "$OUT"

say "$OUT"
cat "$OUT/SHA256SUMS"
[ -n "$SNAPSHOT" ] || printf '\nNext: git push origin %s, then upload these files.\n' "$TAG"
