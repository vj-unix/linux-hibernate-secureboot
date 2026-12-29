This guide should also work on Ubuntu-derived distributions, such as Linux Mint and Zorin OS.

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
