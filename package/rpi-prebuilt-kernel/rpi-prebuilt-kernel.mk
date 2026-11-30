################################################################################
#
# rpi-prebuilt-kernel
#
################################################################################

# Everything comes from the already-extracted rpi-firmware archive.
RPI_PREBUILT_KERNEL_VERSION = $(RPI_FIRMWARE_VERSION)
RPI_PREBUILT_KERNEL_SOURCE =
RPI_PREBUILT_KERNEL_LICENSE = GPL-2.0
RPI_PREBUILT_KERNEL_DEPENDENCIES = rpi-firmware host-kmod
RPI_PREBUILT_KERNEL_INSTALL_IMAGES = YES

RPI_PREBUILT_KERNEL_PRUNE = $(call qstrip,$(BR2_PACKAGE_RPI_PREBUILT_KERNEL_PRUNE))
RPI_PREBUILT_KERNEL_REQUIRED = $(call qstrip,$(BR2_PACKAGE_RPI_PREBUILT_KERNEL_REQUIRED))

# 64-bit kernel8.img pairs with the "<version>-v8+" module tree.
define RPI_PREBUILT_KERNEL_INSTALL_TARGET_CMDS
	set -e; \
	ver=$$(cd $(RPI_FIRMWARE_DIR)/modules && ls -d *-v8+ | head -n 1); \
	[ -n "$$ver" ] || { echo "rpi-prebuilt-kernel: no *-v8+ modules in rpi-firmware"; exit 1; }; \
	echo "rpi-prebuilt-kernel: modules $$ver"; \
	mkdir -p $(TARGET_DIR)/lib/modules; \
	rm -rf $(TARGET_DIR)/lib/modules/$$ver; \
	cp -a $(RPI_FIRMWARE_DIR)/modules/$$ver $(TARGET_DIR)/lib/modules/; \
	for d in $(RPI_PREBUILT_KERNEL_PRUNE); do \
		rm -rf $(TARGET_DIR)/lib/modules/$$ver/kernel/$$d; \
	done; \
	$(HOST_DIR)/sbin/depmod -a -b $(TARGET_DIR) $$ver; \
	for m in $(RPI_PREBUILT_KERNEL_REQUIRED); do \
		find $(TARGET_DIR)/lib/modules/$$ver -name "$$m.ko*" | grep -q . || \
			{ echo "rpi-prebuilt-kernel: required module $$m missing"; exit 1; }; \
	done
endef

define RPI_PREBUILT_KERNEL_INSTALL_IMAGES_CMDS
	$(INSTALL) -D -m 0644 $(RPI_FIRMWARE_DIR)/boot/kernel8.img $(BINARIES_DIR)/Image
endef

$(eval $(generic-package))
