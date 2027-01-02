#!/usr/bin/env bash
# Copy openSUSE:Factory/kernel-source into OBS as kernel-hibernate.
# Usage: opensuse/sync-obs.sh   (DRY_RUN=true to skip the commit; FORCE=true to redo)
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
prj=${OBS_PROJECT:-home:VJUnix}
pkg=${OBS_PACKAGE:-kernel-default}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

upstream=$(osc api '/source/openSUSE:Factory/kernel-source?expand=1' |
    sed -n 's/.*<directory[^>]*srcmd5="\([0-9a-f]*\)".*/\1/p')
[ -n "$upstream" ] || { echo "Cannot read the Factory revision" >&2; exit 1; }

osc co "$prj" "$pkg"
dst=$work/$prj/$pkg
if [ "${FORCE:-false}" != true ] && [ "$(cat "$dst/upstream.srcmd5" 2>/dev/null)" = "$upstream" ]; then
    echo "Up to date ($upstream)"
    exit 0
fi

osc co openSUSE:Factory kernel-source
src=$work/openSUSE:Factory/kernel-source

rm -f "$dst"/*
cp "$src"/* "$dst"/
cd "$dst"

ver=$(sed -n 's/^Version:[[:space:]]*//p' kernel-default.spec)
dir=7.0-7.3
[ "$(printf '%s\n' 7.4 "$ver" | sort -V | head -n1)" = 7.4 ] && dir=7.4
name=0001-lockdown-hibernate.patch

addon=$(mktemp -d -p "$work")
tar -xjf patches.addon.tar.bz2 -C "$addon"
mkdir -p "$addon/patches.addon"
cp "$repo/patches/$dir/$name" "$addon/patches.addon/"
tar -cjf patches.addon.tar.bz2 -C "$addon" patches.addon
printf '\tpatches.addon/%s\n' "$name" >> series.conf

cfg=$(mktemp -d -p "$work")
tar -xjf config.tar.bz2 -C "$cfg"
cp "$cfg/config/x86_64/default" "$cfg/config/x86_64/hibernate"
tar -cjf config.tar.bz2 -C "$cfg" config

sed -e 's/^%define build_flavor.*/%define build_flavor hibernate/' \
    -e 's/^Name:.*/Name:           kernel-hibernate/' \
    -e 's/^%define generate_compile_commands .*/%define generate_compile_commands 0/' \
    kernel-default.spec > kernel-hibernate.spec
grep -q '^%define build_flavor hibernate' kernel-hibernate.spec
grep -q '^Name:.*kernel-hibernate' kernel-hibernate.spec
find . -maxdepth 1 -name '*.spec' ! -name kernel-hibernate.spec -delete
rm -f _multibuild
echo "$upstream" > upstream.srcmd5

osc addremove
osc status
if [ "${DRY_RUN:-false}" = true ]; then
    echo "Dry run: not committing"
    exit 0
fi
osc ci --noservice -m "Sync Factory $ver ($upstream)"

sleep 120
osc results --watch
osc results | tee "$work/results"
grep -q succeeded "$work/results"
