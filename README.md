# linux-hibernate-secureboot
Patched GNU/Linux kernels that support secure boot, along with hibernation support for various Linux distributions.

> [!IMPORTANT]
> Your swapfile/partition must be encrypted. Without the swap being encrypted, an attacker may be able to modify the hibernation image while your computer is offline. Zram does not count; the swap must be on an actual storage device

> [!CAUTION]
> There are some risks involved from using this custom kernel, so please **use at your own risk**! Risks may include:

- **Weaker security.** The patch relaxes kernel lockdown. Someone with root on the running system could tamper with the hibernation image and run code inside the kernel on resume. Disk encryption protects the image while the machine is off, but not while the kernel is running.
- **Trust.** As this is a modified kernel, it runs with full control of your machine. I can assure you that this is safe from malware, but you can always fork or maintain your own version if you don't trust this.
- **Signing key.** Your key is stored without a passphrase so new kernels can be signed automatically. Anyone with root can use it.
- **Boot or data loss.** A kernel may fail to boot or resume. Back up first and keep your distribution's stock kernel installed.
- **Delayed updates.** Builds can lag behind a distribution's security updates, or stop if the patch no longer applies.
- **Memory on disk.** The hibernation image contains passwords and keys. Use full disk encryption, including your swapfile/partition. Without this, there is no point because an attacker could change your hibernate image while the computer is offline.

## Credits and license

The patch comes from [this gist](https://gist.github.com/kelvie/917d456cb572325aae8e3bd94a9c1350) by kelvie, using VinVel’s 7.1.13 update. This repository is licensed under the GNU General Public License v2.0.
