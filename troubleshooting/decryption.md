# Restoring TPM automatic disk unlock

Unlock the disk with your passphrase, then boot the patched kernel with Secure Boot on before re-enrolling. These steps apply to all distributions that have TPM-based auto unlock.

After enrolling the signing key and booting the `+hibernate` kernel with Secure Boot on, find your encrypted partition with `lsblk -f` (the `crypto_LUKS` one).

For **systemd-cryptenroll**, replace the old TPM enrollment:

```bash
sudo systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=PCRS /dev/YOUR_PARTITION
```

Replace `PCRS` with the values you originally used (often `7`). If you used a TPM PIN or a PCR policy, include those options again.

For **Clevis**, find the TPM binding's slot number, then regenerate it:

```bash
sudo clevis luks list -d /dev/YOUR_PARTITION
sudo clevis luks regen -d /dev/YOUR_PARTITION -s SLOT
```

If your setup binds to values that change with the kernel or initramfs (such as PCR 4 or 9), you may have to repeat this after updates.
Network-based Clevis unlock using only Tang generally isn't affected by these measurements, but I don't have another computer to test it.

On openSUSE Tumbleweed, you can reenroll it by running:

```bash
sudo sdbootutil unenroll --method=tpm2
```
then
```bash
sudo PIN=<your-recovery-PIN> sdbootutil enroll --method=tpm2
```
**Supply your recovery PIN if you have it**, if not, then remove it from the command

If you still have your recovery PIN and only need predictions refreshed, ```sudo sdbootutil --ask-pin update-predictions``` can be used instead.
