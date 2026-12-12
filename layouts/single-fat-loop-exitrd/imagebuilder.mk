# Host-only extension loaded by GNU Make's MAKEFILES in the extracted IB.
# prepare_rootfs deliberately removes /boot after FILES has been copied.
# The native top-level build_image submake starts only after that cleanup.
.PHONY: pogowrt-layout-boot-anchor
build_image: pogowrt-layout-boot-anchor
pogowrt-layout-boot-anchor:
	mkdir -m 0755 "$(TARGET_DIR)/boot"
	if [ -n "$(SOURCE_DATE_EPOCH)" ]; then touch -hcd "@$(SOURCE_DATE_EPOCH)" "$(TARGET_DIR)/boot"; fi
