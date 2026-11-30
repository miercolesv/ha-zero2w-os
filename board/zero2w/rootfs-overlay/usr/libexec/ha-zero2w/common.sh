# Shared helpers for HA Zero2W OS init scripts.

# Disk holding the root filesystem, e.g. /dev/mmcblk0 (from root= on cmdline).
boot_disk() {
	root=$(sed -n 's/.*root=\([^ ]*\).*/\1/p' /proc/cmdline)
	case "$root" in
		*mmcblk*p[0-9] | *nvme*p[0-9]) echo "${root%p[0-9]}" ;;
		*) echo "${root%[0-9]}" ;;
	esac
}

# Partition N of the boot disk, e.g. part 4 -> /dev/mmcblk0p4.
part() {
	disk=$(boot_disk)
	case "$disk" in
		*mmcblk* | *nvme*) echo "${disk}p$1" ;;
		*) echo "${disk}$1" ;;
	esac
}
