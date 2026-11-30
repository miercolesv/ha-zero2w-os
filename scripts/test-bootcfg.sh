#!/bin/sh
# Test S04bootcfg (ha-config.txt handling) on the build host.
# Runs in a private mount namespace with tmpfs on /data and /boot, so the
# host is not touched. Needs root (or sudo) and unshare.
#
#   sudo scripts/test-bootcfg.sh
set -eu

[ "${IN_NS:-}" = 1 ] || exec env IN_NS=1 unshare -m "$0" "$@"

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/board/zero2w/rootfs-overlay/etc/init.d/S04bootcfg"
WORK=$(mktemp -d)
mkdir -p /data /boot
mount -t tmpfs none /data
mount -t tmpfs none /boot
mkdir -p /data/etc/ssh-root

# Device mounts and hostname changes are host operations: stub them out.
sed -e 's|^\. /usr/libexec.*||' \
	-e 's|mount -t vfat -o ro,umask=077 "$(part 1)" /boot|true|' \
	-e 's|mount -o remount,r[ow] /boot|true|' \
	-e "s|^ERRORS=.*|ERRORS=$WORK/errors|" \
	-e 's|hostname -F|cat|' "$SCRIPT" > "$WORK/S04bootcfg"

fail() { echo "FAIL: $*"; exit 1; }

cat > /boot/ha-config.txt <<'EOF'
# comment
WIFI_SSID = "My "Home" Net"
WIFI_PASSWORD=pa$$ w0rd"x
WIFI_COUNTRY=gb
HOSTNAME=ha-kitchen
SSH_PUBLIC_KEY=ssh-ed25519 AAAAC3NzaTEST test@host
EOF
sh "$WORK/S04bootcfg" start

conf=/data/etc/wpa_supplicant.conf
grep -qx 'country=GB' "$conf" || fail "country"
grep -qx "	ssid=$(printf 'My "Home" Net' | od -An -tx1 | tr -d ' \n')" "$conf" || fail "ssid"
grep -qx '	psk="pa$$ w0rd"x"' "$conf" || fail "psk"
[ "$(cat /data/etc/hostname)" = ha-kitchen ] || fail "hostname"
grep -qx 'ssh-ed25519 AAAAC3NzaTEST test@host' /data/etc/ssh-root/authorized_keys || fail "ssh key"
[ ! -e /boot/ha-config.txt ] || fail "config not renamed"
grep -qx 'WIFI_PASSWORD=' /boot/ha-config.txt.applied || fail "password not scrubbed"

# Open network, bad hostname, CRLF line endings, key not duplicated.
printf 'WIFI_SSID=Cafe\r\nWIFI_PASSWORD=\r\nHOSTNAME=bad_name!\r\nSSH_PUBLIC_KEY=ssh-ed25519 AAAAC3NzaTEST test@host\r\n' \
	> /boot/ha-config.txt
sh "$WORK/S04bootcfg" start 2>/dev/null
grep -qx '	key_mgmt=NONE' "$conf" || fail "open network"
grep -qx 'country=00' "$conf" || fail "default country"
[ "$(cat /data/etc/hostname)" = ha-kitchen ] || fail "invalid hostname accepted"
[ "$(grep -c AAAAC3NzaTEST /data/etc/ssh-root/authorized_keys)" = 1 ] || fail "duplicate key"

# Too-short password leaves the previous Wi-Fi config alone.
printf 'WIFI_SSID=x\nWIFI_PASSWORD=short\n' > /boot/ha-config.txt
sh "$WORK/S04bootcfg" start 2>/dev/null
grep -qx '	key_mgmt=NONE' "$conf" || fail "short password overwrote config"
grep -q '^# ERROR: WIFI_PASSWORD' /boot/ha-config.txt.applied || fail "error not reported"
[ ! -e /data/etc/wpa_supplicant.conf.new ] || fail "temp file left behind"

rm -rf "$WORK"
echo "PASS"
