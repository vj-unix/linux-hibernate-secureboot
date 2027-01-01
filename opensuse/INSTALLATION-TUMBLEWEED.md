# Installation: openSUSE Tumbleweed (experimental)

Build and install a kernel that can hibernate while Secure Boot lockdown is active.

> [!WARNING]
> **Experimental.** Keep the stock kernel installed and back up your data first.

> [!CAUTION]
> This weakens kernel lockdown. Encryption protects the hibernation image from **offline** tampering, but root on the running system can still modify it before resume.

**Tested:** kernel 7.4.0, x86_64, Secure Boot, LUKS2 + Btrfs, `sdbootutil` boot entries, in a QEMU/KVM VM (QXL video) and on one laptop. Classic GRUB is untested.

## Requirements

- Encrypted swap at least as large as your RAM (a swap file on an encrypted root counts)
- About 60 GB free for the build, and several hours
- An [openSUSE Build Service](https://build.opensuse.org) account
- Distrobox with Podman or Docker
- On the target: your LUKS passphrase, and a BitLocker recovery key if you dual-boot Windows

## 1. Create the build box (host)

```bash
distrobox create --name kbuild \
  --image registry.opensuse.org/opensuse/tumbleweed:latest \
  --home ~/distrobox/kbuild
distrobox enter kbuild
cd ~
```

## 2. Get the source (in the box)

```bash
sudo zypper ref
sudo zypper install osc rpm-build quilt tar bzip2 curl
osc co openSUSE:Factory/kernel-source
cd openSUSE:Factory/kernel-source
```

For a `busybox-which` conflict, choose the option that removes the busybox package.

## 3. Add the patch (kernel 7.4 and later)

```bash
A=$(mktemp -d)
mkdir -p $A/patches.addon
tar -xjf patches.addon.tar.bz2 -C $A
curl -fL -o $A/patches.addon/0001-lockdown-hibernate.patch \
  https://raw.githubusercontent.com/vj-unix/linux-hibernate-secureboot/HEAD/patches/7.4/0001-lockdown-hibernate.patch
tar -cjf patches.addon.tar.bz2 -C $A patches.addon
printf '\tpatches.addon/0001-lockdown-hibernate.patch\n' >> series.conf
sed -i 's/^Release:.*/Release: 0.hibernate/' kernel-default.spec
sed -i 's/^%define generate_compile_commands .*/%define generate_compile_commands 0/' kernel-default.spec
```

## 4. Build

```bash
mkdir -p ~/rpmbuild/SOURCES && cp -r * ~/rpmbuild/SOURCES/
cd ~/rpmbuild/SOURCES
sudo zypper install $(rpmspec -q --buildrequires kernel-default.spec | sed 's/ //g')
rpmbuild -bp kernel-default.spec
grep -r lockdown_hibernate ~/rpmbuild/BUILD --include=hibernate.c   # must print matches
rpmbuild -bb kernel-default.spec 2>&1 | tee ~/build.log
ls ~/rpmbuild/RPMS/x86_64/kernel-default-[0-9]*.rpm
```

## 5. Install (target system)

Copy `kernel-default-<version>-0.hibernate.x86_64.rpm` to the target. Only this package is needed. Check the EFI partition has well over 100 MB free (`df -h /boot/efi`).

Run steps 5 to 8 in one root shell.

```bash
sudo -i
cd /home/YOUR_USER
zypper in sbsigntools mokutil openssl zstd kernel-default-devel
zypper in --oldpackage --allow-unsigned-rpm ./kernel-default-[0-9]*0.hibernate*.rpm
ls /usr/lib/modules
V=7.4.0-0.hibernate-default      # use the name shown above
```

The summary must not remove the stock kernel. The new kernel lives in `/usr/lib/modules/$V/`, not necessarily `/boot`.

To protect it from automatic cleanup, set this in `/etc/zypp/zypp.conf`:

```
multiversion.kernels = latest,latest-1,running,7.4.0-0.hibernate
```

## 6. Sign the kernel and modules

Create a key once per machine. Keep `key.pem` private.

```bash
mkdir -m 700 -p /root/mok && cd /root/mok
openssl req -new -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=hibernate-mok/" \
  -addext "extendedKeyUsage=codeSigning" -keyout key.pem -out cert.pem
openssl x509 -in cert.pem -outform DER -out cert.der

K=/usr/lib/modules/$V/vmlinuz
sbsign --key key.pem --cert cert.pem --output $K $K
sbverify --cert cert.pem $K
```

Sign the modules (takes a few minutes):

```bash
S=/usr/src/linux-obj/x86_64/default/scripts/sign-file
find /usr/lib/modules/$V -name '*.ko' | while read -r f; do "$S" sha256 key.pem cert.pem "$f"; done
find /usr/lib/modules/$V -name '*.ko.zst' | while read -r f; do
  zstd -dq --rm "$f" && "$S" sha256 key.pem cert.pem "${f%.zst}" && zstd -q --rm "${f%.zst}"
done
depmod $V
modinfo -k $V -F signer dm_crypt     # MUST print hibernate-mok before you continue
mokutil --import cert.der            # choose a temporary password
```

## 7. Set up swap and SELinux

Check `swapon --show` and `free -h`. zram cannot be used.

**Encrypted swap partition:** add `resume=UUID=<swap UUID>` to `/etc/kernel/cmdline` and skip to step 8.

**Btrfs swap file** (change `12g` to suit your RAM; `swapoff` and remove any old swap file from `/etc/fstab`):

```bash
DEV=$(findmnt -no SOURCE / | sed 's/\[.*//')
mount -o subvolid=5 $DEV /mnt
btrfs subvolume create /mnt/@/swap
umount /mnt
mkdir /swap
mount -o subvol=@/swap $DEV /swap
btrfs filesystem mkswapfile --size 12g /swap/swapfile
cp /etc/fstab /etc/fstab.bak
cat >> /etc/fstab <<EOF
$DEV /swap btrfs subvol=@/swap 0 0
/swap/swapfile none swap defaults 0 0
EOF
systemctl daemon-reload
swapon /swap/swapfile
```

Fix SELinux. Label **both** the directory and the file, or hibernate fails with "Access denied":

```bash
zypper in policycoreutils-python-utils
semanage fcontext -a -t root_t '/swap'              # use -m if the rule exists
semanage fcontext -a -t swapfile_t '/swap/swapfile'
restorecon -v /swap /swap/swapfile
ls -Zd /swap /swap/swapfile                         # root_t and swapfile_t
```

Add resume support:

```bash
btrfs inspect-internal map-swapfile -r /swap/swapfile    # prints the offset
echo 'add_dracutmodules+=" resume "' > /etc/dracut.conf.d/resume.conf
```

Add to the line in `/etc/kernel/cmdline`: `resume=UUID=<filesystem UUID> resume_offset=<offset>`

## 8. Create the boot entry

`/etc/kernel/cmdline` must be one line containing:

- `root=` matching `cat /proc/cmdline` (e.g. `/dev/mapper/cr_root`, **not** the LUKS partition)
- `resume=` (plus `resume_offset=` for a swap file)
- `lockdown_hibernate`

Regenerate the entry **after** signing, so the initrd gets signed modules:

```bash
sdbootutil remove-kernel $V
sdbootutil add-kernel $V
sdbootutil update-all-entries
find /boot/efi -type f -size 0 -ls                          # no kernel or initrd listed
sbverify --cert /root/mok/cert.pem /boot/efi/opensuse-tumbleweed/$V/linux-*
btrfs subvolume get-default /                               # your snapshot number N
sdbootutil set-default opensuse-tumbleweed-$V-N.conf        # replace N
```

**Classic GRUB (untested):** put the options in `/etc/default/grub`, then run `dracut -f --kver $V` and `grub2-mkconfig -o /boot/grub2/grub.cfg`.

## 9. Reboot and verify

Reboot, choose **Enroll MOK → Continue → Yes**, and boot the `0.hibernate` entry.

```bash
uname -r                               # ...0.hibernate-default
mokutil --sb-state                     # SecureBoot enabled
cat /sys/kernel/security/lockdown      # not [none]
cat /sys/power/state                   # includes disk
sudo getenforce                        # Enforcing
sudo systemctl hibernate
```

Power on, boot the same entry, and check your apps are still open. Repeat several times.

## 10. Re-enroll TPM2 auto-unlock (optional, systemd-boot)

Enrolling a MOK or changing boot files can make the TPM stop unlocking the disk. Type your passphrase, boot the hibernate kernel, then first try:

```bash
sudo sdbootutil update-predictions
```

Reboot. If you are still asked for the passphrase, re-enroll:

```bash
sudo sdbootutil unenroll --method=tpm2
sudo sdbootutil enroll --method=tpm2+pin     # or --method=tpm2 for no boot PIN
```

- Save the **recovery PIN/key** it prints, somewhere off this machine.
- Keep your LUKS passphrase. Do not remove it.
- `tpm2+pin` is safer on a laptop: `tpm2` alone unlocks the disk for whoever powers it on.
- If it reports a missing TPM or unsupported pcrlock, stay with the passphrase.

Reboot, then test hibernate and resume again.

## Errors encountered

| Error | Cause and fix |
|---|---|
| `busybox-which` conflicts with `which` | Remove the busybox package in the box. |
| `1 out of 4 hunks FAILED` | Old patch on kernel 7.4. Use `patches/7.4/`. |
| `File not found: compile_commands.json` | Set `generate_compile_commands 0` (step 3). |
| `File listed twice`, `absolute symlink` | Warnings; ignore. |
| `Signature verification failed [6-File is unsigned]` | Expected for a local RPM. Use `--allow-unsigned-rpm`. |
| `has lower version than the installed one` | Add `--oldpackage`. |
| `scp: No route to host` | Start `sshd` and run `firewall-cmd --add-service=ssh`. |
| Kernel not in `/boot` | Normal. Check `/usr/lib/modules` and `sdbootutil list-entries`. |
| `Security Policy Violation` at boot | Kernel copy unsigned, stale, or key not enrolled. Redo steps 6 and 8. |
| `Failed to open /root/mok/cert.der` | Not root, or no key on this machine. |
| `find: missing argument to -exec` | Line broken on pasting. Use the loop in step 6. |
| `Key was rejected by service`, waiting for `cr_root` | Unsigned modules in the initrd. Boot stock, redo steps 6 and 8. |
| Empty output from `modinfo -F signer` | Modules unsigned (ours were `.ko`, not `.ko.zst`). Redo step 6. |
| `Failed to hash PE binary: Bad message` | 0-byte kernel on the EFI partition. Re-add the entry, then `sdbootutil update-predictions`. |
| `root=/dev/vda2` in cmdline | Use the `/dev/mapper/...` device. |
| `Sleep verb 'hibernate' is not configured...` | Stock kernel booted. |
| `Call to Hibernate failed: Access denied` | SELinux: `/swap` unlabeled (step 7). Check `ausearch -m AVC,USER_AVC -ts recent`. |
| `S4 not allowed when VIRGL is enabled` | VM: turn off 3D acceleration. |
| VM returns to boot menu on resume | VM: use QXL, not Virtio. |

## Known issues (VM only)

With QXL and KDE Plasma on Wayland, clicks may stop registering after resume, and ending the session may freeze (`kwin_wayland` graphics buffer errors).

## Updating

New stock kernels do not include the patch. Rebuild and repeat steps 2 to 9, reusing your key. Resume with the same kernel you hibernated from, and do not boot another OS in between.

## Uninstall

Boot the stock kernel, then:

```bash
sudo -i
V=7.4.0-0.hibernate-default
sdbootutil list-entries                  # find the stock entry
sdbootutil set-default STOCK_ENTRY.conf
sdbootutil remove-kernel $V
zypper rm kernel-default-7.4.0-0.hibernate     # confirm only this version is removed
mokutil --delete /root/mok/cert.der      # reboot and confirm
```

Remove `lockdown_hibernate` from `/etc/kernel/cmdline` and the extra version from `/etc/zypp/zypp.conf`, then run `sdbootutil update-all-entries`.
