# HA Zero2W OS

A minimal, purpose-built Linux image for the **Raspberry Pi Zero 2 W** whose only job is running **Home Assistant**.

The official Home Assistant OS needs at least 2 GB of RAM and doesn't target this board. This image gets Home Assistant Core running in 512 MB by stripping out everything else.

## Design

| Choice | Why |
|---|---|
| Raspberry Pi's **prebuilt 64-bit kernel** | Same kernel Raspberry Pi ships and tests, taken from the same firmware release as the GPU firmware and device trees; nothing to compile. Unneeded module groups (sound, video, GPU) are dropped. |
| Buildroot, aarch64, **musl** | Home Assistant dropped 32-bit ARM. musl lets the image use Home Assistant's own prebuilt `musllinux` wheels unchanged, so nothing is compiled for the target. |
| **Native HA Core** (no Docker, no Supervisor) | Containers and the Supervisor cost RAM the board doesn't have. HA runs straight from BusyBox init and is restarted automatically. |
| jemalloc via `LD_PRELOAD` | The same allocator setup the official HA containers use; musl's allocator is slow and fragments under Python. |
| zram swap (75% of RAM, zstd) | Compressed swap in RAM instead of wearing out the SD card. |
| `gpu_mem=16` + cut-down GPU firmware | Headless, so ~100 MB more RAM for Home Assistant. |
| Read-only root, state on `/data` | Survives power cuts, and leaves room for A/B updates later. |
| Lean `configuration.yaml` | `default_config` is replaced by an explicit list, leaving out voice/Assist, cloud, go2rtc and camera streaming. |

Included services: Home Assistant Core, avahi (answers for `<hostname>.local`), Mosquitto MQTT (localhost only by default), BlueZ for the onboard Bluetooth, wpa_supplicant (WPA2/WPA3), Dropbear SSH (key-only), NTP, hardware watchdog.

### SD card layout

| Partition | Content |
|---|---|
| p1 `BOOT` (vfat, 64 MB) | firmware, kernel, `config.txt`, `ha-config.txt` |
| p2 `rootfs-a` (ext4, read-only) | the system |
| p3 `rootfs-b` | reserved for A/B updates |
| p4 `hadata` (ext4) | created on first boot to fill the card: HA config, database, SSH keys, Wi-Fi |

## Installing

1. Download `ha-zero2w-os-*.img.xz` from the latest release (or the build artifacts) and flash it with Raspberry Pi Imager ("Use custom") or `xz -dc image.img.xz | sudo dd of=/dev/sdX bs=4M conv=fsync`.
2. On the `BOOT` partition, copy `ha-config.txt.example` to `ha-config.txt` and fill in Wi-Fi details (and optionally a hostname and an SSH public key).
3. Boot. First boot creates the data partition, joins Wi-Fi and starts Home Assistant. The first start takes several minutes.
4. Open `http://homeassistant.local:8123` (or the hostname you chose).

After it's applied, `ha-config.txt` is renamed to `ha-config.txt.applied` with the Wi-Fi password removed. To change settings, drop in a new `ha-config.txt`.

SSH in as `root` with the key you configured. Logs: `/var/log/home-assistant.log` (RAM; HA's log viewer shows the same).

## Building

You need a Linux host with the usual [Buildroot prerequisites](https://buildroot.org/downloads/manual/manual.html#requirement) and [`uv`](https://docs.astral.sh/uv/) (`pip install uv`).

```sh
make              # downloads Buildroot 2026.08.2, builds output/images/sdcard.img
make menuconfig   # change options; then `make savedefconfig`
```

GitHub Actions builds the image on every push, smoke-tests it, and publishes a release for `v*` tags. The image builds on a 30-core Ubicloud runner (`ubicloud-standard-30`; needs the Ubicloud GitHub app on this repo). To use another runner, set the repository variable `BUILD_RUNNER` (Settings → Secrets and variables → Actions → Variables), e.g. `ubuntu-24.04`.

`scripts/smoke-test.sh output/target` runs the built system's Python under QEMU user-mode on an x86 host: it imports every preinstalled integration, starts Home Assistant, and waits for the web server. Needs `qemu-user-static`.

### Customising Home Assistant

* **Version**: `BR2_PACKAGE_HOMEASSISTANT_CORE_VERSION` (menuconfig → External options).
* **Preinstalled integrations**: `package/homeassistant-core/integrations.txt`. Their Python requirements are baked into the image, so they load without downloads. Anything else still works; HA installs it at runtime into `/data`.
* **Translations**: `BR2_PACKAGE_HOMEASSISTANT_CORE_LANGUAGES` (e.g. `"en pt"`). Only English is kept by default, which saves ~290 MB. Missing languages fall back to English.

The build fails if any native module in the HA install isn't AArch64 or needs a library missing from the image (`check-elf.py`).

## Limitations

* No add-ons or Supervisor; HA reports this as a Core installation, which upstream no longer officially supports.
* 512 MB is tight. Keep integrations lean; avoid cameras/streaming, local voice, and heavy custom components.
* Wi-Fi only (2.4 GHz). Use a good power supply; brownouts corrupt SD cards.

## Roadmap

* A/B updates into `rootfs-b` (RAUC or SWUpdate)
* Backup/restore helper
* USB gadget Ethernet for setup without Wi-Fi
* Running HA as an unprivileged user with only the network capabilities it needs
