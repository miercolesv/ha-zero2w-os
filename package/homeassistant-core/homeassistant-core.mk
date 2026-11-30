################################################################################
#
# homeassistant-core
#
################################################################################

HOMEASSISTANT_CORE_VERSION = $(call qstrip,$(BR2_PACKAGE_HOMEASSISTANT_CORE_VERSION))
HOMEASSISTANT_CORE_SITE = $(BR2_EXTERNAL_HA_ZERO2W_PATH)/package/homeassistant-core/src
HOMEASSISTANT_CORE_SITE_METHOD = local
HOMEASSISTANT_CORE_LICENSE = Apache-2.0
HOMEASSISTANT_CORE_DEPENDENCIES = host-python3 python3 jemalloc zlib ca-certificates

HOMEASSISTANT_CORE_SITE_PACKAGES = usr/lib/python$(PYTHON3_VERSION_MAJOR)/site-packages
HOMEASSISTANT_CORE_INTEGRATIONS = $(call qstrip,$(BR2_PACKAGE_HOMEASSISTANT_CORE_INTEGRATIONS))
HOMEASSISTANT_CORE_LANGUAGES = $(call qstrip,$(BR2_PACKAGE_HOMEASSISTANT_CORE_LANGUAGES))

define HOMEASSISTANT_CORE_BUILD_CMDS
	@command -v uv >/dev/null || { echo "uv is required on the build host: pip install uv"; exit 1; }
	$(HOST_DIR)/bin/python3 $(@D)/ha-resolve.py \
		--version $(HOMEASSISTANT_CORE_VERSION) \
		--python-version $(PYTHON3_VERSION) \
		--integrations $(HOMEASSISTANT_CORE_INTEGRATIONS) \
		--languages "$(HOMEASSISTANT_CORE_LANGUAGES)" \
		--work $(@D)/stage \
		--cache $(DL_DIR)/homeassistant-core-uv
endef

# musllinux wheels link against Alpine's libc soname.
define HOMEASSISTANT_CORE_INSTALL_TARGET_CMDS
	mkdir -p $(TARGET_DIR)/$(HOMEASSISTANT_CORE_SITE_PACKAGES)
	rsync -a $(@D)/stage/site-packages/ $(TARGET_DIR)/$(HOMEASSISTANT_CORE_SITE_PACKAGES)/
	$(INSTALL) -D -m 0755 $(@D)/stage/uv $(TARGET_DIR)/usr/bin/uv
	ln -sf ld-musl-aarch64.so.1 $(TARGET_DIR)/lib/libc.musl-aarch64.so.1
	$(INSTALL) -D -m 0644 $(@D)/stage/domains.txt \
		$(TARGET_DIR)/usr/share/ha-zero2w/preinstalled-integrations.txt
	$(HOST_DIR)/bin/python3 $(@D)/check-elf.py \
		$(TARGET_DIR)/$(HOMEASSISTANT_CORE_SITE_PACKAGES) \
		--sysroot $(TARGET_DIR) --readelf $(TARGET_READELF)
endef

$(eval $(generic-package))
