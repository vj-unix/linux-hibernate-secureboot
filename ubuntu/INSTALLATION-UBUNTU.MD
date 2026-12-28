## Prerequisites
There are two ways, via swapfile and swap partition.

<details>
<summary>Swapfile (default on Ubuntu)</summary>

1. Ubuntu does have a swapfile by default, but you can verify with:

```swapon --show```

You should see something like:
```NAME      TYPE SIZE USED PRIO```

```/swap.img file   4G   0B   -1```

2. Also, make sure that your swap is 1.5x-2.0x your RAM. For example, if you have 8 GB of RAM, you should ideally have 11-12 GB of swap memory.
You must then configure GRUB accordingly. Firstly, you must find the UUID of your swapfile. You can do this by running:
```sudo findmnt -no UUID -T /swap.img```

The string of numbers and letters it prints out is the UUID. Copy it.

3. You must then go into /etc/default/grub and set the UUID of the swapfile, in the ```resume=UUID=[UUID]``` argument which must be placed in the ```GRUB_CMDLINE_LINUX``` line

For example:
```GRUB_CMDLINE_LINUX_DEFAULT="quiet splash resume=UUID=932eb8b5-e770-4bcd-95bd-e9088367d900" # Example```

4. You must then find the offset of the swapfile in the filesystem. You can find this by running:

```sudo filefrag -v /swap.img | awk '$1=="0:" {gsub(/\.\./,"",$4); print $4}'```

The string of numbers it prints out is the resume offset. In my case, it is ```1675264```. Copy this as well.

5. You must also apply this to /etc/default/grub, to the right of the ```resume=UUID=``` text, and add: ```resume_offset=[OFFSET]```

For example:
```GRUB_CMDLINE_LINUX_DEFAULT="quiet splash resume=UUID=932eb8b5-e770-4bcd-95bd-e9088367d900 resume_offset=1675264" # Example```
</details>

<details>
<summary>Swap partition (custom configurations)</summary>

1. Verify that you have a swap partition in the first place with ```swapon --show```

You should get something like:
```NAME           TYPE      SIZE USED PRIO```

```/dev/nvme0n1p3 partition  16G   0B   -2```

2. Find the UUID of your swap partition. You can find it with:

```lsblk -o NAME,FSTYPE,UUID | grep swap```

The string of numbers and letters is your UUID for the partition.
Copy the UUID. (for example, 932eb8b5-e770-4bcd-95bd-e9088367d900).

3. Open /etc/default/grub with a text editor (e.g., sudo nano /etc/default/grub) and add ```resume=UUID=[UUID]``` to the GRUB_CMDLINE_LINUX_DEFAULT line (no resume_offset is needed for a dedicated partition).

```GRUB_CMDLINE_LINUX_DEFAULT="quiet splash resume=UUID=932eb8b5-e770-4bcd-95bd-e9088367d900" # Example```

4. Update GRUB with ```sudo update-grub```
</details>



