# Hibernation with Secure Boot on Ubuntu

The PPA is built for **Ubuntu 26.04 (resolute)** on amd64, and has been tested in a virtual machine. Derivatives such as Linux Mint and Zorin OS are untested, and releases based on an older Ubuntu version can't use these packages.

> [!IMPORTANT]
> Your swap must be encrypted. A swap file inside a LUKS-encrypted root meets this. A swap partition needs its own persistent LUKS encryption, unlocked at boot (random-key encrypted swap can't resume).

> [!WARNING]
> This kernel has no Ubuntu ZFS or v4l2loopback modules. Don't use it if you boot from ZFS. Keep the stock kernel installed.

## Prerequisites

There are two ways to set up hibernation: using a swapfile or a swap partition.

<details>
<summary>Swapfile (default on Ubuntu and derivatives)</summary>

1. Ubuntu uses a swapfile by default, but you can verify this with:

   ```bash
   swapon --show
   ```

   You should see something like:

   ```text
   NAME      TYPE SIZE USED PRIO
   /swap.img file   4G   0B   -1
   ```

2. Make sure your swap is 1.5–2 times the size of your RAM. For example, if you have 8 GB of RAM, you should ideally have 12–16 GB of swap.

3. Find the UUID of the filesystem containing your swapfile:

   ```bash
   sudo findmnt -no UUID -T /swap.img
   ```

   Copy the string of numbers and letters it prints. This is the UUID.

4. Find the offset of the swapfile within the filesystem:

   ```bash
   sudo filefrag -v /swap.img | awk '$1=="0:" {gsub(/\.\./,"",$4); print $4}'
   ```

   The number it prints is the resume offset (in my case, `1675264`). Copy this as well.

5. Open `/etc/default/grub` with a text editor (e.g., `sudo nano /etc/default/grub`) and add `resume=UUID=[UUID] resume_offset=[OFFSET]` to the `GRUB_CMDLINE_LINUX_DEFAULT` line. For example:

   ```bash
   GRUB_CMDLINE_LINUX_DEFAULT="quiet splash resume=UUID=932eb8b5-e770-4bcd-95bd-e9088367d900 resume_offset=1675264" # Example
   ```

6. Update GRUB:

   ```bash
   sudo update-grub
   ```

</details>

<details>
<summary>Swap partition (custom configurations)</summary>

1. Verify that you have a swap partition:

   ```bash
   swapon --show
   ```

   You should see something like:

   ```text
   NAME           TYPE      SIZE USED PRIO
   /dev/nvme0n1p3 partition  16G   0B   -2
   ```

2. Find the UUID of your swap partition:

   ```bash
   lsblk -o NAME,FSTYPE,UUID | grep swap
   ```

   Copy the UUID (for example, `932eb8b5-e770-4bcd-95bd-e9088367d900`).

3. Open `/etc/default/grub` with a text editor (e.g., `sudo nano /etc/default/grub`) and add `resume=UUID=[UUID]` to the `GRUB_CMDLINE_LINUX_DEFAULT` line. No `resume_offset` is needed for a dedicated partition. For example:

   ```bash
   GRUB_CMDLINE_LINUX_DEFAULT="quiet splash resume=UUID=932eb8b5-e770-4bcd-95bd-e9088367d900" # Example
   ```

4. Update GRUB:

   ```bash
   sudo update-grub
   ```

</details>

## Install the kernel

1. Add the PPA:

   ```bash
   sudo add-apt-repository ppa:vj-unix/ubuntu-hibernate-secureboot
   sudo apt update
   ```

2. Install the kernel and the signing tools:

   ```bash
   VER=$(apt-cache search --names-only '^linux-image-unsigned-.*\+hibernate-generic$' | awk '{print $1}' | sed 's/^linux-image-unsigned-//' | sort -V | tail -n1)
   echo "$VER"   # should print a version ending in +hibernate-generic
   sudo apt install linux-image-unsigned-$VER linux-modules-$VER linux-headers-$VER sbsigntool mokutil openssl
   ```

**Don't reboot yet.** The kernel must be signed first.

## Sign the kernel for Secure Boot

1. Open a root shell:

   ```bash
   sudo -i
   ```

2. Create a signing key (only once). It has no passphrase, so anyone with root access can use it:

   ```bash
   mkdir -p -m 700 /root/hibernate-mok
   cd /root/hibernate-mok
   openssl req -new -x509 -newkey rsa:2048 -nodes -days 3650 \
     -subj "/CN=hibernate-mok/" -keyout key.pem -out cert.pem
   openssl x509 -in cert.pem -outform DER -out cert.der
   ```

3. Sign the kernel and check the signature:

   ```bash
   cd /root/hibernate-mok
   K=$(ls /boot/vmlinuz-*+hibernate-generic | sort -V | tail -n1)
   echo "$K"   # the newest +hibernate kernel
   sbsign --key key.pem --cert cert.pem --output $K $K
   sbverify --cert cert.pem $K
   ```

4. Enroll the key (only once), setting a one-time password when asked, then leave the root shell:

   ```bash
   mokutil --import cert.der
   exit
   ```

## Enable hibernation and reboot

1. Add `lockdown_hibernate` to `GRUB_CMDLINE_LINUX_DEFAULT` in `/etc/default/grub`, keeping your `resume` options.

2. Update GRUB and reboot:

   ```bash
   sudo update-grub
   sudo reboot
   ```

3. On the blue screen, choose **Enroll MOK → Continue → Yes**, enter the one-time password, and reboot.

4. If another kernel boots, pick the `+hibernate` one under **Advanced options for Ubuntu**.

## Test

```bash
uname -r              # should contain +hibernate
mokutil --sb-state    # should say SecureBoot enabled
sudo systemctl hibernate
```

## Updates

New kernel versions are **not installed automatically** by `apt upgrade`, because each has a different package name. To update, run the commands in step 2 of **Install the kernel** again (after `sudo apt update`), then repeat step 3 of **Sign the kernel** before rebooting. Your key only needs to be enrolled once.

## Troubleshooting

- **"bad shim signature":** the kernel isn't signed with an enrolled key. Boot the stock kernel and repeat the signing steps.
- **Stuck on the splash screen when resuming:** the disk passphrase prompt may be hidden. Type your passphrase and press Enter.
- **Returns to the lock screen:** check `sudo journalctl -b -k | grep "PM:"`. "Image allocation is short" means there wasn't enough free memory.
- **Freezes after resume in a VM:** Virtio graphics froze in testing, while QXL worked.
- **Can't boot because of a broken hibernation image:** add `noresume` to the kernel line in GRUB for one boot. Unsaved work is lost.

## Uninstall

Boot the stock kernel, then remove all installed `+hibernate` kernels:

```bash
sudo apt remove $(dpkg-query -W -f='${Package}\n' 'linux-*+hibernate*')
sudo add-apt-repository --remove ppa:vj-unix/ubuntu-hibernate-secureboot
```

Then remove `lockdown_hibernate` from `/etc/default/grub` and run `sudo update-grub`.
