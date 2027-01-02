# Installation: openSUSE Tumbleweed (experimental)

Install a kernel that can hibernate while Secure Boot lockdown is active.

> [!WARNING]
> **Experimental and unofficial.** Keep the stock kernel installed and back up first. I encountered some problems when testing on real hardware.

> [!CAUTION]
> This weakens kernel lockdown. Encryption protects the hibernation image while the computer is off, but root on the running system can still modify it before resume. Enrolling the key below also means your computer trusts **anything signed by the `home:VJUnix` OBS project**.

**Tested:** kernel 7.4.0, x86_64, Secure Boot, SELinux enforcing, LUKS2 + Btrfs, `sdbootutil` boot entries, on one laptop and a QEMU/KVM VM. Classic GRUB is untested.

## 1. Before you start

- Secure Boot on: `mokutil --sb-state`
- Encrypted root and swap: `lsblk -f`
- At least 300 MB free on the EFI partition: `df -h /boot/efi`
- Your LUKS passphrase, and your BitLocker recovery key if you dual-boot Windows

## 2. Install

```bash
sudo zypper ar -f https://download.opensuse.org/repositories/home:/VJUnix/openSUSE_Tumbleweed/ hibernate
sudo zypper ref          # check the key belongs to home:VJUnix
sudo zypper in opensuse-kernel-hibernate-sb
```

This installs `kernel-hibernate` (already signed, no manual signing needed), adds `lockdown_hibernate` to the kernel command line and queues the certificate for enrollment.

Check the certificate before you accept it:

```bash
sudo mokutil --list-new | grep -A1 -E 'SHA1|VJUnix'
```

Expected SHA1 fingerprint: `f2:37:75:4d:01:65:b3:7b:05:a3:16:7b:10:07:55:20:48:b3:54:b0`

If nothing is queued and the key is not enrolled, run `sudo hibernate-kernel-setup`.

## 3. Set up swap

Disk-backed swap is required (zram does not count), ideally at least the size of your RAM. Run as root (`sudo -i`).

**Encrypted swap partition:** add `resume=UUID=<swap UUID>` to `/etc/kernel/cmdline`, then go to step 4.

**Btrfs swap file** (change `12g`; first `swapoff` and remove any old swap file from `/etc/fstab`):

```bash
DEV=$(findmnt -no SOURCE / | sed 's/\[.*//')
mount -o subvolid=5 $DEV /mnt
btrfs subvolume create /mnt/@/swap
umount /mnt
mkdir /swap
mount -o subvol=@/swap $DEV /swap
btrfs filesystem mkswapfile --size 12g /swap/swapfile
cp /etc/fstab /etc/fstab.bak
cat >> /etc/fstab <<EOT
$DEV /swap btrfs subvol=@/swap 0 0
/swap/swapfile none swap defaults 0 0
EOT
systemctl daemon-reload
swapon /swap/swapfile
```

Label both the directory and the file for SELinux:

```bash
zypper in policycoreutils-python-utils
semanage fcontext -a -t root_t '/swap'              # use -m if the rule exists
semanage fcontext -a -t swapfile_t '/swap/swapfile'
restorecon -v /swap /swap/swapfile
```

Add resume support:

```bash
echo 'add_dracutmodules+=" resume "' > /etc/dracut.conf.d/resume.conf
findmnt -no UUID -T /swap/swapfile
btrfs inspect-internal map-swapfile -r /swap/swapfile
```

Add to the single line in `/etc/kernel/cmdline`, using the two values above:

```
resume=UUID=<UUID> resume_offset=<offset>
```

## 4. Update the boot entries

`/etc/kernel/cmdline` must have `root=` matching `cat /proc/cmdline` (on encrypted installs a `/dev/mapper/...` device), `resume=`, and `lockdown_hibernate`.

```bash
sudo sdbootutil update-all-entries
sudo sdbootutil list-entries
sudo btrfs subvolume get-default /        # .../.snapshots/N/snapshot
sudo sdbootutil set-default ENTRY.conf    # the -hibernate entry ending in -N
```

If there is no `-hibernate` entry, run `ls /usr/lib/modules`, then `sudo sdbootutil add-kernel <the -hibernate name>`.

## 5. Reboot and test

At the blue screen choose **Enroll MOK → Continue → Yes**. The password is the one you set, otherwise usually your root password (the screen may use a US layout).

```bash
uname -r                               # ends in -hibernate
cat /sys/kernel/security/lockdown      # not [none]
cat /sys/power/state                   # includes disk
sudo systemctl hibernate
```

Power on, boot the same entry, and check your apps are still open. Repeat a few times.

## 6. TPM auto-unlock (if you use it)

If you are asked for your passphrase, unlock, boot the hibernate kernel and run:

```bash
sudo sdbootutil update-predictions
```

If it still asks after a reboot, re-enroll. Keep your passphrase and any recovery PIN.

```bash
sudo sdbootutil unenroll --method=tpm2
sudo sdbootutil enroll --method=tpm2+pin     # or tpm2 for no boot PIN
```

## Updating

`sudo zypper dup` installs new `kernel-hibernate` builds when the repository has them. They can lag behind Tumbleweed. After updating, check `uname -r`, as the default boot entry may not be the newest hibernate kernel. Do not resume with a different kernel, or boot another OS while hibernated.

## Troubleshooting

| Problem | Cause and fix |
|---|---|
| `Security Policy Violation` | Key not enrolled. Boot stock, run `hibernate-kernel-setup`. |
| `Sleep verb 'hibernate' is not configured` | Stock kernel booted, or no usable swap. |
| `Access denied` on hibernate | Check `sudo ausearch -m AVC,USER_AVC -ts recent`; label the swap directory and file. |
| No free space on `/boot/efi` | Remove old kernels with `zypper rm`, never the one running or your only stock kernel. |
| `Failed to hash PE binary` | Look for a 0-byte kernel on the EFI partition, then `sdbootutil remove-kernel` and `add-kernel` for that version. |
| Waiting for `cr_root`, `Key was rejected` | Boot stock. Check `modinfo -k <version> -F signer dm_crypt`. |
| VM: `S4 not allowed when VIRGL is enabled` | Disable 3D acceleration. |
| VM: resume returns to boot menu | Use QXL video. |

In a VM with QXL and KDE Wayland, clicks may stop working after resume.

## Uninstall

Boot the stock kernel first.

```bash
sudo mokutil --delete /etc/uefi/certs/F237754D.crt   # before removing the packages
sudo sdbootutil list-entries
sudo sdbootutil set-default STOCK_ENTRY.conf
sudo zypper rm opensuse-kernel-hibernate-sb kernel-hibernate   # stock kernel-default must stay
sudo zypper rr hibernate
sudo reboot                                          # confirm the key removal
```

## How it is built

A GitHub Actions job (`.github/workflows/obs.yml`) runs `opensuse/sync-obs.sh`, which copies `openSUSE:Factory/kernel-source`, adds the patch from `patches/`, builds it as the `hibernate` flavor and commits it to OBS. To build your own, fork the repository and set `OBS_PROJECT` to your project; your certificate and fingerprint will differ.
