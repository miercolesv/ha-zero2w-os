#!/bin/sh
# Adapt the target tree to a read-only root with persistent state on /data.
set -eu

TARGET="$1"

mkdir -p "$TARGET/data" "$TARGET/boot"

# /var/lib holds daemon state (Bluetooth pairings, dbus machine-id,
# mosquitto persistence). Ship its build-time content as a factory copy
# and point /var/lib at the data partition.
if [ -d "$TARGET/var/lib" ] && [ ! -L "$TARGET/var/lib" ]; then
	rm -rf "$TARGET/usr/share/factory/var/lib"
	mkdir -p "$TARGET/usr/share/factory/var"
	mv "$TARGET/var/lib" "$TARGET/usr/share/factory/var/lib"
fi
ln -snf /data/var/lib "$TARGET/var/lib"

# SSH host keys and root's authorized_keys persist on /data.
ln -snf /data/etc/dropbear "$TARGET/etc/dropbear"
mkdir -p "$TARGET/root"
ln -snf /data/etc/ssh-root "$TARGET/root/.ssh"

# Buildroot's ifupdown scripts would try to DHCP eth0; Wi-Fi is handled
# by S41wifi. Keep loopback only.
printf 'auto lo\niface lo inet loopback\n' > "$TARGET/etc/network/interfaces"

VERSION="$(cd "$BR2_EXTERNAL_HA_ZERO2W_PATH" && git describe --tags --always --dirty 2>/dev/null || echo dev)"
cat > "$TARGET/etc/os-release" <<OSR
NAME="HA Zero2W OS"
ID=ha-zero2w-os
VERSION_ID=$VERSION
PRETTY_NAME="HA Zero2W OS $VERSION"
OSR
