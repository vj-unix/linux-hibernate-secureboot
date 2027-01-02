# linux-hibernate-secureboot
Patched GNU/Linux kernels that support secure boot, along with hibernation support for various Linux distributions.

> [!IMPORTANT]
> Your swapfile/partition must be encrypted. Without the swap being encrypted, an attacker may be able to modify the hibernation image while your computer is offline. Encryption only protects against offline changes: root on the running system can still alter the image. Zram does not count; the swap must be on an actual storage device

> [!CAUTION]
> There are some risks involved from using this custom kernel, so please **use at your own risk**! Risks may include:
> - **Weaker security** - The patch relaxes kernel lockdown. Someone with root on the running system could tamper with the hibernation image and run code inside the kernel on resume. Disk encryption protects the image while the machine is off, but not while the kernel is running.
> - **Trust** - As this is a modified kernel, it runs with full control of your machine.  Review the [patch](patches/) and build scripts, or fork and build your own.
> - **Signing key (Fedora and Ubuntu)** - Your key is stored without a passphrase so new kernels can be signed automatically. Anyone with root can use it.
> - **Signing key (openSUSE)** - Kernels are signed by the `home:VJUnix` OBS project. Enrolling its certificate means your computer trusts anything that project signs.
> - **Boot or data loss** - A kernel may fail to boot or resume. Back up first and keep your distribution's stock kernel installed.
> - **Delayed updates** - Builds can lag behind a distribution's security updates, or stop if the patch no longer applies.
> - **Memory on disk** - The hibernation image contains passwords and keys. Use full disk encryption, including your swapfile/partition. Without this, there is no point because an attacker could change your hibernate image while the computer is offline.
> - **NVIDIA support** - Just like normal hibernation, NVIDIA hibernation and resume may not work as expected, depending on your GPU.

I'm not saying that these issues will arise to you, but I need to make the risks involved clear.

> [!WARNING]
> **TPM-based automatic disk unlock may stop working.** If you use `systemd-cryptenroll` or Clevis with a TPM, changing the kernel (such as switching to this custom one), boot options, initramfs or Secure Boot keys can make it ask for your passphrase. **Make sure you have your LUKS passphrase or recovery key before installing.**
> See [Restoring TPM automatic unlock](troubleshooting/decryption.md) for more in-depth instructions on how to fix this.

## Installation

### Fedora Linux

Quick Install

```bash
sudo dnf copr enable vj-unix/fedora-kernel-hibernate-sb
sudo dnf install fedora-kernel-hibernate-sb
sudo hibernate-kernel-setup
sudo reboot
```
On first setup, choose a one-time password when asked, and enter it. At the blue MOK Manager screen after rebooting, select **Enroll MOK** and enter the password you have just created.

See [Fedora installation instructions](fedora/INSTALLATION-FEDORA.md) for more in-depth instructions, how this works, and an uninstallation guide.

### Ubuntu Linux

Quick Install

Tested on real hardware. This kernel has **no Ubuntu ZFS or v4l2loopback modules**, so don't use it if you boot from ZFS.

**Set up swap and resume first**, using the [full Ubuntu guide](ubuntu/INSTALLATION-UBUNTU.MD). Then:

```bash
sudo add-apt-repository ppa:vj-unix/ubuntu-hibernate-secureboot
sudo apt update
sudo apt install linux-hibernate-secureboot
sudo mokutil --import /root/hibernate-mok/cert.der
sudo reboot
```
On first setup, choose a one-time password when you run ```sudo mokutil --import /root/hibernate-mok/cert.der``` and enter it. At the blue MOK Manager screen after rebooting, select **Enroll MOK** and enter the password you have just created.

Again, see the [full Ubuntu guide](ubuntu/INSTALLATION-UBUNTU.MD) for a more in-depth installation tutorial, and troubleshooting.

### openSUSE Tumbleweed (experimental)

**Set up swap and resume** by following the [full openSUSE guide](opensuse/INSTALLATION-TUMBLEWEED.md). Install with:

```bash
sudo zypper ar -f https://download.opensuse.org/repositories/home:/VJUnix/openSUSE_Tumbleweed/ hibernate
sudo zypper ref
sudo zypper in opensuse-kernel-hibernate-sb
```

At the blue MOK Manager screen, select **Enroll MOK**. Certificate SHA1 fingerprint:
`f2:37:75:4d:01:65:b3:7b:05:a3:16:7b:10:07:55:20:48:b3:54:b0`

Debian and manual installation instructions are planned.

## Credits and license

The patch comes from [this gist](https://gist.github.com/kelvie/917d456cb572325aae8e3bd94a9c1350) by kelvie, using VinVel’s 7.1.13 update, along with my own update for 7.4+ kernels. This repository is licensed only under the GNU General Public License v2.0.
