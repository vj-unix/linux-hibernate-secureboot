#!/usr/bin/env bash
# Prepare (and optionally build) the patched Ubuntu kernel.
# Usage: ubuntu/build.sh            local test build of .deb packages
#        ubuntu/build.sh source     source package only, for a PPA
# Run on the target Ubuntu release with deb-src enabled and build deps installed.
set -euo pipefail

mode=${1:-binary}
repo=$(cd "$(dirname "$0")/.." && pwd)
work=${WORKDIR:-$HOME/ubuntu-kernel-build}

[ ! -e "$work" ] || { echo "$work exists; remove it or set WORKDIR" >&2; exit 1; }
mkdir -p "$work" && cd "$work"

apt-get source "linux${SOURCE_VERSION:+=$SOURCE_VERSION}"
cd linux-*/
ver=$(make -s kernelversion)
dir=7.0-7.3
if [ "$(printf '%s\n' 7.4 "$ver" | sort -V | head -n1)" = 7.4 ]; then
  dir=7.4
fi
patch_file=$repo/patches/$dir/0001-lockdown-hibernate.patch

# Code changes only: the documentation hunk does not apply to Ubuntu.
filterdiff -p1 -i 'kernel/*' "$patch_file" | patch -p1 --fuzz=0 --no-backup-if-mismatch

. debian/debian.env
base=$(dpkg-parsechangelog -l "$DEBIAN/changelog" -S Version)   # e.g. 7.0.0-56.56
series=$(dpkg-parsechangelog -l "$DEBIAN/changelog" -S Distribution)
series=${series%%-*}
upstream=${base%-*}
rev=${base##*-}; abi=${rev%%.*}; upload=${rev#*.}       # e.g. 56 and 56
new_abi=$((900 + abi))                                          # 56 -> 956+hibernate
version=$upstream-$new_abi+hibernate.$upload${REBUILD:+.$REBUILD}

export DEBFULLNAME=${DEBFULLNAME:-Local Builder}
export DEBEMAIL=${DEBEMAIL:-builder@localhost}
dch -c "$DEBIAN/changelog" -v "$version" -D "$series" --force-distribution \
    "Add lockdown hibernate support"

# PKG_ABI is compiled into C code, so it must stay numeric (956, not 956+hibernate).
sed -i 's/-DPKG_ABI=$(abinum)/-DPKG_ABI=$(firstword $(subst +, ,$(abinum)))/' debian/rules.d/0-common-vars.mk
grep -q 'DPKG_ABI=$(firstword' debian/rules.d/0-common-vars.mk

# Don't depend on Ubuntu's ZFS/v4l2loopback packages, which don't exist for this ABI.
sed -i 's/^do_linux_main_modules_depends ?= true/do_linux_main_modules_depends ?= false/' \
    debian/rules.d/0-common-vars.mk
grep -q '^do_linux_main_modules_depends ?= false' debian/rules.d/0-common-vars.mk

# Build only the generic flavour.
sed -i -E 's/^(flavours[[:space:]]*=).*/\1 generic/' "$DEBIAN/rules.d/amd64.mk"

fakeroot debian/rules clean

if grep -q 'linux-main-modules' debian/control; then
    echo "module dependencies are still in debian/control" >&2; exit 1
fi

if [ "$mode" = source ]; then
    dpkg-buildpackage -S -sa -d -us -uc
    SERIES=$series bash "$repo/ubuntu/meta.sh" "$upstream-$new_abi+hibernate.$upload${REBUILD:+.$REBUILD}" "$work"
else
    fakeroot debian/rules binary-headers binary-generic
fi
echo "Done: $version in $work"
