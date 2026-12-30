#!/usr/bin/env bash
# Create the linux-hibernate-secureboot metapackage source.
# Usage: ubuntu/meta.sh KERNEL_VERSION [OUTDIR]     e.g. 7.0.0-956+hibernate.56
set -euo pipefail

kver=${1:?usage: meta.sh KERNEL_VERSION [OUTDIR]}
out=${2:-$HOME/meta-build}
series=${SERIES:-resolute}

upstream=${kver%-*}                 # 7.0.0
rest=${kver##*-}                    # 956+hibernate.56[.rebuild]
abi=${rest%%.*}                     # 956+hibernate
k=$upstream-$abi-generic
version=$upstream.${abi%%+*}.${rest#*.}${META_REBUILD:++$META_REBUILD}

name=linux-hibernate-secureboot
src=$out/$name-$version
[ ! -e "$src" ] || { echo "$src already exists" >&2; exit 1; }
mkdir -p "$src/debian/source" && cd "$src"

who="${DEBFULLNAME:-Local Builder} <${DEBEMAIL:-builder@localhost}>"
cat > debian/changelog <<EOT
$name ($version) $series; urgency=medium

  * Track kernel $k.

 -- $who  $(date -R)
EOT

cat > debian/control <<EOT
Source: $name
Section: kernel
Priority: optional
Maintainer: $who
Build-Depends: debhelper-compat (= 13)

Package: $name
Architecture: amd64
Depends: linux-image-unsigned-$k, linux-modules-$k, linux-headers-$k,
 sbsigntool, mokutil, openssl, \${misc:Depends}
Description: Kernel that can hibernate with Secure Boot on
 Installs the newest patched kernel and signs it with a local key.
EOT

printf '#!/usr/bin/make -f\n%%:\n\tdh $@\n' > debian/rules
chmod +x debian/rules
echo "3.0 (native)" > debian/source/format

cat > sign-kernel <<'EOT'
#!/bin/sh
# Sign +hibernate kernels with the local key. Also runs as a kernel postinst hook.
set -e
dir=/root/hibernate-mok
sign() {
    case $1 in *+hibernate-generic) ;; *) return 0 ;; esac
    img=/boot/vmlinuz-$1
    [ -f "$img" ] || return 0
    sbverify --cert "$dir/cert.pem" "$img" >/dev/null 2>&1 && return 0
    if [ ! -f "$dir/key.pem" ]; then
        echo "WARNING: $img is NOT signed: $dir/key.pem is missing." >&2
        echo "Restore the key and run /usr/lib/linux-hibernate-secureboot/sign-kernel before rebooting." >&2
        return 0
    fi
    sbsign --key "$dir/key.pem" --cert "$dir/cert.pem" --output "$img" "$img"
}
if [ -n "${1:-}" ]; then
    sign "$1"
else
    for f in /boot/vmlinuz-*+hibernate-generic; do sign "${f#/boot/vmlinuz-}"; done
fi
EOT

printf 'GRUB_CMDLINE_LINUX="$GRUB_CMDLINE_LINUX lockdown_hibernate"\n' > 99-hibernate-secureboot.cfg

cat > debian/install <<'EOT'
sign-kernel usr/lib/linux-hibernate-secureboot
99-hibernate-secureboot.cfg etc/default/grub.d
zz-hibernate-sign etc/kernel/postinst.d
EOT
printf '#!/bin/sh\nset -e\n[ ! -x /usr/lib/linux-hibernate-secureboot/sign-kernel ] || /usr/lib/linux-hibernate-secureboot/sign-kernel "$1"\n' > zz-hibernate-sign
chmod +x sign-kernel zz-hibernate-sign

cat > debian/postinst <<'EOT'
#!/bin/sh
set -e
dir=/root/hibernate-mok
if [ "$1" = configure ]; then
    if [ ! -f "$dir/cert.pem" ]; then
        mkdir -p -m 700 "$dir"
        (umask 077; openssl req -new -x509 -newkey rsa:2048 -nodes -days 3650 \
            -subj "/CN=hibernate-mok/" -keyout "$dir/key.pem" -out "$dir/cert.pem")
    fi
    [ -f "$dir/cert.der" ] || openssl x509 -in "$dir/cert.pem" -outform DER -out "$dir/cert.der"
    /usr/lib/linux-hibernate-secureboot/sign-kernel
    update-grub
    if ! mokutil --test-key "$dir/cert.der" 2>/dev/null | grep -q "already"; then
        echo "IMPORTANT: enroll the signing key before rebooting into the new kernel:"
        echo "  sudo mokutil --import $dir/cert.der"
    fi
fi
#DEBHELPER#
EOT

dpkg-buildpackage -S -d -us -uc
echo "Source package for $name $version is in $out"
