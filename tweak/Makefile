TARGET := iphone:clang:latest:16.0
ARCHS := arm64
FINALPACKAGE := 1

# dm.pl defaults to lzma, which is not installed on every build machine; the release pipeline packages
# with gzip anyway. Keep a clean `gmake package` working without an environment variable.
THEOS_PLATFORM_DEB_COMPRESSION_TYPE ?= gzip
export THEOS_PLATFORM_DEB_COMPRESSION_TYPE

SG_VERSION := $(or $(VERSION),$(shell python3 -c 'import json; d = json.load(open("../update.json")); print(d.get("version") or d["alpha"])' 2>/dev/null),0.0.0)
SG_CODENAME := Patchs_and_Fixs
PACKAGE_VERSION := $(SG_VERSION)

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := spotifyglass

spotifyglass_FILES := $(shell find Sources -name '*.m' -o -name '*.x' -o -name '*.swift' | sort)
spotifyglass_CFLAGS := -fobjc-arc -ISources -DSG_VERSION=\"$(SG_VERSION)\" -DSG_CODENAME=\"$(SG_CODENAME)\"
# Do not add -Wl,-no_uuid here: current iOS refuses to load an image that has no LC_UUID.
spotifyglass_LDFLAGS :=
spotifyglass_FRAMEWORKS := UIKit QuartzCore UniformTypeIdentifiers PhotosUI MediaPlayer CoreImage AudioToolbox AVFoundation CoreVideo ImageIO CoreHaptics Accelerate Network CoreML CoreMotion CoreText NaturalLanguage Security

spotifyglass_LOGOS_DEFAULT_GENERATOR := internal

SG_AUDIO := ../vendor/audio
spotifyglass_OBJ_FILES := $(SG_AUDIO)/build/ios/libsgaudio.a
Sources/Shared/AudioEffects/SGDSPCrossfeed.m_CFLAGS := -isystem $(SG_AUDIO)/libbs2b
Sources/Shared/AudioEffects/SGDSPLiveprog.m_CFLAGS := -isystem $(SG_AUDIO)/wdl/eel2

include $(THEOS_MAKE_PATH)/tweak.mk

spotifyglass.all.tweak.variables: sg-audio
.PHONY: sg-audio
sg-audio:
	@$(MAKE) --no-print-directory -C $(SG_AUDIO) PLATFORM=ios

before-all::
	@bash ../scripts/check-layers.sh Sources

# The substrate stub in this Theos install records an absolute /Library path, while the app ships
# CydiaSubstrate.framework inside Frameworks and RC1 linked it through @rpath. Rewrite the dependency
# after linking and sign again; assert it so a rootless install cannot silently regress.
after-all::
	@set -e; \
	bin="$(THEOS_OBJ_DIR)/spotifyglass.dylib"; \
	test -f "$$bin"; \
	if otool -L "$$bin" | grep -Fq '/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate'; then \
		install_name_tool -change /Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate @rpath/CydiaSubstrate.framework/CydiaSubstrate "$$bin"; \
	fi; \
	$(TARGET_CODESIGN) $(TARGET_CODESIGN_FLAGS) "$$bin"; \
	otool -L "$$bin" | grep -Fq '@rpath/CydiaSubstrate.framework/CydiaSubstrate'; \
	echo "spotifyglass: CydiaSubstrate loads through @rpath"
