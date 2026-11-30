# HA Zero2W OS - top-level build wrapper around Buildroot.
#
#   make              build output/images/sdcard.img
#   make menuconfig   adjust the configuration
#   make savedefconfig  write changes back to configs/
#   make <target>     any other Buildroot target (e.g. linux-menuconfig)

BUILDROOT_VERSION := 2026.08.2
BUILDROOT_SHA256  := bc9497c8e3a734c277e541e2f7fcf9a6275dc92f75bd2f753b05981c54be8705
BUILDROOT_TARBALL := buildroot-$(BUILDROOT_VERSION).tar.xz
BUILDROOT_URL     := https://buildroot.org/downloads/$(BUILDROOT_TARBALL)

TOP       := $(CURDIR)
BR_DIR    := $(TOP)/buildroot-$(BUILDROOT_VERSION)
O         ?= $(TOP)/output
DEFCONFIG := ha_zero2w_defconfig
BR_MAKE    = $(MAKE) -C $(BR_DIR) O=$(O) BR2_EXTERNAL=$(TOP)

.DEFAULT_GOAL := all

$(BR_DIR)/Makefile:
	curl -fL --retry 3 -o $(TOP)/$(BUILDROOT_TARBALL) $(BUILDROOT_URL)
	echo "$(BUILDROOT_SHA256)  $(TOP)/$(BUILDROOT_TARBALL)" | sha256sum -c -
	tar -C $(TOP) -xf $(TOP)/$(BUILDROOT_TARBALL)
	rm -f $(TOP)/$(BUILDROOT_TARBALL)

$(O)/.config: $(BR_DIR)/Makefile configs/$(DEFCONFIG)
	$(BR_MAKE) $(DEFCONFIG)

.PHONY: all
all: $(O)/.config
	@command -v uv >/dev/null || { echo "uv is required: pip install uv"; exit 1; }
	$(BR_MAKE)

.PHONY: savedefconfig
savedefconfig: $(O)/.config
	$(BR_MAKE) savedefconfig BR2_DEFCONFIG=$(TOP)/configs/$(DEFCONFIG)

.PHONY: distclean
distclean:
	rm -rf $(O) $(BR_DIR)

# Anything else goes straight to Buildroot.
%: $(O)/.config
	$(BR_MAKE) $@
