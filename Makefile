export THEOS ?= /Volumes/Optane/theos
export COPYFILE_DISABLE := 1

_THEOS_LOCAL_DATA_DIR := /Volumes/Optane/Caches/komari6-theos
TARGET := iphone:clang:10.3:6.0
ARCHS := armv7
FINALPACKAGE := 1
DEBUG := 0
INSTALL_TARGET_PROCESSES = Komari6

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = Komari6

Komari6_FILES = $(filter-out %/._%, \
	$(wildcard Sources/*.m) \
	$(wildcard Sources/*/*.m) \
	$(wildcard Sources/*/*/*.m) \
	$(wildcard Vendor/qrcodegen/*.c))

Komari6_FRAMEWORKS = UIKit Foundation CoreFoundation CoreGraphics QuartzCore Security CFNetwork SystemConfiguration
Komari6_LIBRARIES = z sqlite3 gcc_s.1

Komari6_CFLAGS = -fobjc-arc -fblocks -O2 -DNDEBUG -Wall -Wno-deprecated-declarations -Wno-unused-function \
	-Werror=partial-availability \
	-IVendor/openssl/include -IVendor/qrcodegen \
	-ISources -ISources/App -ISources/Core -ISources/Models \
	-ISources/UI/Common -ISources/UI/Overview -ISources/UI/Nodes \
	-ISources/UI/NodeDetail -ISources/UI/Sites -ISources/UI/Admin -ISources/UI/Settings

Komari6_LDFLAGS = -Wl,-U,_objc_msgSend_stret -Wl,-segalign,4000 -Wl,-dead_strip \
	Vendor/openssl/lib/libssl.a Vendor/openssl/lib/libcrypto.a

Komari6_USE_MODULES = 0
Komari6_INSTALL_PATH = /Applications
Komari6_RESOURCE_DIRS = Resources

include $(THEOS_MAKE_PATH)/application.mk

before-stage::
	@mkdir -p "$(_THEOS_LOCAL_DATA_DIR)"

before-package::
	@find "$(THEOS_STAGING_DIR)" -name '._*' -delete 2>/dev/null || true
	@chmod -R u+rwX,go+rX,go-w "$(THEOS_STAGING_DIR)"
	@if [ -d "$(THEOS_STAGING_DIR)/Applications/Komari6.app" ]; then \
		find "$(THEOS_STAGING_DIR)/Applications/Komari6.app" -type f -exec chmod 0644 {} +; \
		if [ -f "$(THEOS_STAGING_DIR)/Applications/Komari6.app/Komari6" ]; then chmod 0755 "$(THEOS_STAGING_DIR)/Applications/Komari6.app/Komari6"; fi; \
	fi
	@chmod 0755 "$(THEOS_STAGING_DIR)/DEBIAN"
