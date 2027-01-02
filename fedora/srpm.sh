#!/bin/bash
set -euo pipefail

dnf install -y koji rpm-build rpmdevtools redhat-rpm-config kernel-srpm-macros copr-cli

TOP=/build/rpmbuild
mkdir -p $TOP /build
cd /build
koji download-build --arch=src kernel-$KVER
rpm -Uvh --define "_topdir $TOP" kernel-$KVER.src.rpm

ver=${KVER%%-*}
dir=7.0-7.3
if [ "$(printf '%s\n' 7.4 "$ver" | sort -V | head -n1)" = 7.4 ]; then
  dir=7.4
fi
cp /work/patches/$dir/0001-lockdown-hibernate.patch $TOP/SOURCES/
cd $TOP/SPECS
sed -i '/^Patch999999/i Patch2: 0001-lockdown-hibernate.patch' kernel.spec
sed -i '/^ApplyOptionalPatch linux-kernel-test.patch/i ApplyOptionalPatch 0001-lockdown-hibernate.patch' kernel.spec
sed -i 's/^# define buildid .local/%define buildid .hibernate/' kernel.spec
sed -i 's/%global signkernel 1/%global signkernel 0/' kernel.spec

sed -i '1i %global _with_baseonly 1\n%global _without_debuginfo 1\n%global _without_efiuki 1' kernel.spec

grep -q '^Patch2: 0001-lockdown' kernel.spec
grep -q '^ApplyOptionalPatch 0001-lockdown' kernel.spec
grep -q '^%define buildid .hibernate' kernel.spec

rpmbuild -bs --define "_topdir $TOP" kernel.spec

sed "s/@KVER@/$KVER/" /work/fedora/meta/fedora-kernel-hibernate-sb.spec > $TOP/SPECS/meta.spec
cp /work/fedora/meta/95-hibernate-sign.install /work/fedora/meta/hibernate-kernel-setup $TOP/SOURCES/
rpmbuild -bs --define "_topdir $TOP" --define "_srcrpmdir /build/meta" $TOP/SPECS/meta.spec

if [ "${DRY_RUN:-false}" = true ]; then
    echo "Dry run: source packages built, nothing submitted"
    exit 0
fi

mkdir -p ~/.config
(umask 077; printf '%s\n' "$COPR_CONFIG" > ~/.config/copr)
OUT=$(copr-cli build --nowait --timeout 36000 --chroot "fedora-${KVER##*.fc}-x86_64" "$COPR_PROJECT" $TOP/SRPMS/*.src.rpm)
echo "$OUT"
ID=$(echo "$OUT" | awk '/^Created builds:/ {print $3}')

OUT=$(copr-cli build --nowait --after-build-id "$ID" --chroot "fedora-${KVER##*.fc}-x86_64" "$COPR_PROJECT" /build/meta/*.src.rpm)
echo "$OUT"
META_ID=$(echo "$OUT" | awk '/^Created builds:/ {print $3}')

# Exits non-zero if either build fails.
copr-cli watch-build "$ID" "$META_ID"
