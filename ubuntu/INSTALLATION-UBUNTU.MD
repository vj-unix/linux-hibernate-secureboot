# Hibernation with Secure Boot on Ubuntu

The PPA is built for **Ubuntu 26.04 (resolute) and 26.10 (stonking)** on amd64, and has been tested in a virtual machine and on real hardware. Derivatives such as Linux Mint and Zorin OS are untested, and releases based on an older Ubuntu version can't use these packages.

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

6. Update GRUB and initramfs:

   ```bash
   sudo update-grub
   sudo dracut -f --regenerate-all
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
   sudo dracut -f --regenerate-all
   ```

</details>

## Install the kernel

```bash
sudo add-apt-repository ppa:vj-unix/ubuntu-hibernate-secureboot
sudo apt update
sudo apt install linux-hibernate-secureboot
```

This installs the newest patched kernel, creates a signing key in `/root/hibernate-mok`, signs the kernel and adds the `lockdown_hibernate` boot option. The key has no passphrase, so anyone with root access can use it.

## Enroll the signing key (only once)

```bash
sudo mokutil --import /root/hibernate-mok/cert.der
sudo reboot
```

Set a one-time password when asked. On the blue screen, choose **Enroll MOK → Continue → Yes**, enter it, and reboot. If another kernel boots, pick the `+hibernate` one under **Advanced options for Ubuntu**.

## Optional: protect the signing key

Anyone who steals the key can sign boot files that your computer will trust. For better protection, move it to an encrypted USB drive:

```bash
sudo cp /root/hibernate-mok/key.pem /path/to/encrypted-usb/
sudo rm /root/hibernate-mok/key.pem
```

Keep `cert.pem` and `cert.der` where they are. Updates will then warn that the new kernel is unsigned. **Before rebooting**, plug in the drive and run:

```bash
sudo ln -s /path/to/encrypted-usb/key.pem /root/hibernate-mok/key.pem
sudo /usr/lib/linux-hibernate-secureboot/sign-kernel
sudo rm /root/hibernate-mok/key.pem   # removes only the link
```

Deleting a file may not erase it from an SSD. If that matters, create a new key and enroll it, keeping the private key off the internal disk, and remove the old one with `mokutil --delete`. This does not protect against an attacker with root while the drive is plugged in, or remove the other risks of relaxing lockdown.

## Test

```bash
uname -r              # should contain +hibernate
mokutil --sb-state    # should say SecureBoot enabled
sudo systemctl hibernate
```

## Updates

`sudo apt update && sudo apt upgrade` installs new versions of this kernel and signs them automatically. Check the output for errors before rebooting. New versions can lag behind Ubuntu's.

## Add Hibernate to the power menu (optional)

Ubuntu usually hides the Hibernate option. First make sure `sudo systemctl hibernate` hibernates **and resumes** correctly.

1. Allow logged-in users at the computer to hibernate:

   ```bash
   sudo tee /etc/polkit-1/rules.d/10-enable-hibernate.rules > /dev/null <<'EOF'
   polkit.addRule(function(action, subject) {
       if ((action.id == "org.freedesktop.login1.hibernate" ||
            action.id == "org.freedesktop.login1.hibernate-multiple-sessions") &&
           subject.local && subject.active) {
           return polkit.Result.YES;
       }
   });
   EOF
   sudo reboot
   ```

2. **GNOME (the default Ubuntu desktop)** also needs an extension. Install Extension Manager:

   ```bash
   sudo apt install gnome-shell-extension-manager
   ```

   Open it and search for **Power Off Options**, by axelitama. Install it only if it's listed as compatible with your GNOME version.

3. **Other desktops**, such as KDE Plasma, should show Hibernate after step 1 without an extension.

To undo this, delete `/etc/polkit-1/rules.d/10-enable-hibernate.rules` and remove the extension.

## Troubleshooting

- **"bad shim signature":** boot the stock kernel, run `sudo /usr/lib/linux-hibernate-secureboot/sign-kernel`, and check that you enrolled the key.
- **Returns to the lock screen:** check `sudo journalctl -b -k | grep "PM:"`. "Image allocation is short" means there wasn't enough free memory; expand your swapfile/swap partition using the steps at the top of this file.
- **Freezes after resume in a VM:** Virtio graphics froze in testing, while QXL worked.
- **Can't boot because of a broken hibernation image:** add `noresume` to the kernel line in GRUB for one boot. Unsaved work is lost.

## Uninstall

Boot the stock kernel, then run:

```bash
sudo apt purge linux-hibernate-secureboot $(dpkg-query -W -f='${Package}\n' 'linux-*+hibernate*')
sudo update-grub
sudo add-apt-repository --remove ppa:vj-unix/ubuntu-hibernate-secureboot
```
