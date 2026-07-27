# WhoIsCallingCC — stable Button architecture (Daikin path)
THEOS_PACKAGE_SCHEME ?= roothide
export THEOS_PACKAGE_SCHEME
export ARCHS = arm64 arm64e

TARGET := iphone:clang:latest:14.0
PACKAGE_VERSION = 1.0.1
FINALPACKAGE = 1

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = WhoIsCallingCC

$(BUNDLE_NAME)_FILES = WhoIsCallingCCModule.m
$(BUNDLE_NAME)_CFLAGS = -fobjc-arc
$(BUNDLE_NAME)_FRAMEWORKS = UIKit Foundation CoreFoundation AudioToolbox
$(BUNDLE_NAME)_INSTALL_PATH = /Library/ControlCenter/Bundles
# Same as Daikin: resolve CCUI* at runtime (do NOT subclass CCUIToggleModule)
$(BUNDLE_NAME)_LDFLAGS = -Wl,-undefined,dynamic_lookup -Wl,-no_fixup_chains

include $(THEOS_MAKE_PATH)/bundle.mk

after-install::
	install.exec "killall -9 SpringBoard 2>/dev/null || true"
