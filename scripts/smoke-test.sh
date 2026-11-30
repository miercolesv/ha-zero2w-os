#!/bin/bash
# Smoke-test a built root filesystem on an x86 host using QEMU user-mode.
#
#   scripts/smoke-test.sh [TARGET_DIR] [TIMEOUT_SECONDS]
#
# 1. Imports every preinstalled integration and the native extensions
#    (catches broken wheels, missing libraries, damaged ELF files).
# 2. Starts Home Assistant with a minimal config, waits for the web server
#    and the onboarding API, then stops it and checks the log.
#
# Needs qemu-aarch64-static (Debian/Ubuntu: qemu-user-static) and curl.
set -euo pipefail

TARGET=$(realpath "${1:-output/target}")
TIMEOUT=${2:-1200}
QEMU=${QEMU:-qemu-aarch64-static}
PY=("$QEMU" "$TARGET/usr/bin/python3")
DOMAINS="$TARGET/usr/share/ha-zero2w/preinstalled-integrations.txt"

WORK=$(mktemp -d)
trap 'kill "${HA_PID:-0}" 2>/dev/null || true; rm -rf "$WORK"' EXIT

export QEMU_LD_PREFIX="$TARGET"
export HOME="$WORK/home" TMPDIR="$WORK/tmp"
export LD_PRELOAD=/usr/lib/libjemalloc.so.2
export MALLOC_CONF="background_thread:true,narenas:2"
mkdir -p "$HOME" "$TMPDIR"

echo "== Python: $("${PY[@]}" -c 'import sys, platform; print(sys.version.split()[0], platform.machine())')"

echo "== Importing preinstalled integrations and native modules"
"${PY[@]}" - "$DOMAINS" <<'PYEOF'
import importlib
import sys
import traceback

native = [
    "aiohttp", "bcrypt", "ciso8601", "cryptography.hazmat.bindings._rust",
    "dbus_fast", "fnv_hash_fast", "isal.isal_zlib", "lru", "multidict",
    "nacl.bindings", "orjson", "PIL._imaging", "propcache", "sqlalchemy",
    "ulid_transform", "yarl", "zeroconf", "bleak", "habluetooth",
]
domains = [d for d in open(sys.argv[1]).read().split() if d]
failed = []
for name in native + [f"homeassistant.components.{d}" for d in domains]:
    try:
        importlib.import_module(name)
    except Exception:
        failed.append(name)
        traceback.print_exc()
print(f"imported {len(native) + len(domains) - len(failed)} modules, {len(failed)} failed")
if failed:
    print("FAILED:", " ".join(failed))
    sys.exit(1)
PYEOF

echo "== Starting Home Assistant (timeout ${TIMEOUT}s)"
CFG="$WORK/config"
mkdir -p "$CFG"
cat > "$CFG/configuration.yaml" <<'EOF'
frontend:
config:
history:
logbook:
energy:
mobile_app:
sun:
recorder:
  purge_keep_days: 1
logger:
  default: info
EOF

"${PY[@]}" -m homeassistant --config "$CFG" --log-file "$CFG/ha.log" \
	> "$WORK/console.log" 2>&1 &
HA_PID=$!

start=$(date +%s)
up=0
while [ $(($(date +%s) - start)) -lt "$TIMEOUT" ]; do
	if ! kill -0 "$HA_PID" 2>/dev/null; then
		echo "Home Assistant exited early"
		tail -50 "$WORK/console.log"
		exit 1
	fi
	if curl -sf -o /dev/null http://127.0.0.1:8123/api/onboarding; then
		up=1
		break
	fi
	sleep 5
done
elapsed=$(($(date +%s) - start))

if [ "$up" -ne 1 ]; then
	echo "Home Assistant did not answer within ${TIMEOUT}s"
	tail -80 "$CFG/ha.log" 2>/dev/null || tail -80 "$WORK/console.log"
	exit 1
fi
echo "web server up after ${elapsed}s (emulated, far slower than real hardware)"
curl -sf http://127.0.0.1:8123/api/onboarding; echo

# Give the rest of startup time to finish, then stop cleanly.
sleep 60
grep -E 'VmHWM|VmRSS' "/proc/$HA_PID/status" | sed 's/^/qemu process (includes emulator overhead): /'
kill -TERM "$HA_PID"
for _ in $(seq 1 120); do kill -0 "$HA_PID" 2>/dev/null || break; sleep 1; done
HA_PID=

echo "== Log check"
grep -E ' (ERROR|CRITICAL) ' "$CFG/ha.log" || true
if grep -E 'Setup failed for|Error during setup of component|Attempting install of|Unable to install package|Unable to import' "$CFG/ha.log"; then
	echo "FAIL: integration setup problems (see above)"
	exit 1
fi
echo "PASS"
