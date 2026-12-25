FRAMEWORK_PATH = -F/System/Library/PrivateFrameworks
FRAMEWORK      = -framework Carbon -framework Cocoa -framework SkyLight -framework Security
CLI_FLAGS      =
BUILD_FLAGS    = -std=c11 -Wall -Wextra -g -O0 -fvisibility=hidden -mmacosx-version-min=27.0 -fno-objc-arc -arch arm64
NAME           = yabai-plus
BUILD_PATH     = ./bin
DOC_PATH       = ./doc
ASSET_PATH     = ./assets
OSAX_SRC       = ./src/osax/payload_bin.c ./src/osax/loader_bin.c ./src/osax/rfs_payload_bin.c
YABAI_SRC      = ./src/manifest.m $(OSAX_SRC)
APP_SRC        = $(wildcard ./app/*.swift)
APP_FLAGS      = -Onone
APP_OBJECT     = $(BUILD_PATH)/app.o
OSAX_PATH      = ./src/osax
INFO_PLIST     = $(ASSET_PATH)/Info.plist
APP_NAME       = yabai+
APP_BUNDLE     = $(BUILD_PATH)/$(APP_NAME).app
APP_CONTENTS   = $(APP_BUNDLE)/Contents
VERSION        = $(shell awk '/^\#define (MAJOR|MINOR|PATCH) /{ printf "%s%s", dot, $$3; dot = "." }' ./src/yabai.c)
BINS           = $(APP_CONTENTS)/MacOS/$(APP_NAME) $(APP_CONTENTS)/MacOS/$(NAME) $(APP_CONTENTS)/Info.plist

.PHONY: all asan tsan install man icon archive sign clean-build clean

all: clean-build $(BINS)

asan: BUILD_FLAGS=-std=c11 -Wall -Wextra -g -O0 -fvisibility=hidden -fsanitize=address,undefined -mmacosx-version-min=27.0 -fno-objc-arc -arch arm64
asan: clean-build $(BINS)

tsan: BUILD_FLAGS=-std=c11 -Wall -Wextra -g -O0 -fvisibility=hidden -fsanitize=thread,undefined -mmacosx-version-min=27.0 -fno-objc-arc -arch arm64
tsan: clean-build $(BINS)

install: BUILD_FLAGS=-std=c11 -Wall -Wextra -DNDEBUG -O3 -fvisibility=hidden -mmacosx-version-min=27.0 -fno-objc-arc -arch arm64
install: APP_FLAGS=-O
install: clean-build $(BINS)

$(OSAX_SRC): $(OSAX_PATH)/loader.m $(OSAX_PATH)/payload.m $(OSAX_PATH)/arm64_payload.m $(OSAX_PATH)/rfs_payload.m $(OSAX_PATH)/animator.m $(OSAX_PATH)/spring.h $(OSAX_PATH)/common.h ./src/names.h ./src/misc/hashtable.h
	xcrun clang $(OSAX_PATH)/payload.m -shared -fPIC -O3 -mmacosx-version-min=27.0 -arch arm64e -o $(OSAX_PATH)/payload $(FRAMEWORK_PATH) -framework SkyLight -framework Foundation -framework QuartzCore -framework Carbon
	xcrun clang $(OSAX_PATH)/loader.m -O3 -mmacosx-version-min=27.0 -arch arm64e -o $(OSAX_PATH)/loader -framework Cocoa -lbsm
	# Apple Silicon Macs that run the arm64e.x1 slice of Dock.app (e.g. M6 on macOS 27) map the shared cache
	# at a different slide than arm64e processes. The loader resolves libsystem addresses in its own process,
	# so it must run as the same slice as its target. Add an arm64e.x1 slice when the toolchain supports it.
	if xcrun clang $(OSAX_PATH)/loader.m -O3 -mmacosx-version-min=27.0 -arch arm64e.x1 -o $(OSAX_PATH)/loader_x1 -framework Cocoa -lbsm; then \
		xcrun lipo -create $(OSAX_PATH)/loader $(OSAX_PATH)/loader_x1 -output $(OSAX_PATH)/loader; \
	fi
	rm -f $(OSAX_PATH)/loader_x1
	xcrun clang $(OSAX_PATH)/rfs_payload.m -shared -fPIC -fobjc-arc -O2 -mmacosx-version-min=27.0 -arch arm64 -arch arm64e -o $(OSAX_PATH)/rfs_payload -framework Cocoa
	xxd -i -a $(OSAX_PATH)/payload $(OSAX_PATH)/payload_bin.c
	xxd -i -a $(OSAX_PATH)/rfs_payload $(OSAX_PATH)/rfs_payload_bin.c
	xxd -i -a $(OSAX_PATH)/loader $(OSAX_PATH)/loader_bin.c
	rm -f $(OSAX_PATH)/payload
	rm -f $(OSAX_PATH)/loader
	rm -f $(OSAX_PATH)/rfs_payload

man:
	command -v asciidoctor >/dev/null 2>&1 && asciidoctor -b manpage $(DOC_PATH)/$(NAME).asciidoc -o $(DOC_PATH)/$(NAME).1 || true

# The icon of the application, from the picture. The result is in the repository.
icon:
	rm -rf $(BUILD_PATH)/icon.iconset
	mkdir -p $(BUILD_PATH)/icon.iconset
	for size in 16 32 128 256 512; do \
		sips -z $$size $$size $(ASSET_PATH)/icon/2x/icon-512px@2x.png --out $(BUILD_PATH)/icon.iconset/icon_$${size}x$${size}.png >/dev/null; \
		sips -z $$((size * 2)) $$((size * 2)) $(ASSET_PATH)/icon/2x/icon-512px@2x.png --out $(BUILD_PATH)/icon.iconset/icon_$${size}x$${size}@2x.png >/dev/null; \
	done
	iconutil -c icns $(BUILD_PATH)/icon.iconset -o $(ASSET_PATH)/AppIcon.icns
	rm -rf $(BUILD_PATH)/icon.iconset

archive: man install sign
	ditto -c -k --keepParent $(APP_BUNDLE) $(BUILD_PATH)/$(NAME)-v$(VERSION).zip

SIGN_IDENTITY ?= $(shell security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application:" | head -n 1 | sed -e 's/.*"\([^"]*\)".*/\1/')
ifeq ($(strip $(SIGN_IDENTITY)),)
SIGN_IDENTITY := -
endif

# From the inside to the outside: the signature of the application covers the command in it.
sign:
	xattr -cr $(APP_BUNDLE)
	codesign -fs "$(SIGN_IDENTITY)" --options runtime --timestamp --identifier $(NAME) $(APP_CONTENTS)/MacOS/$(NAME)
	codesign -fs "$(SIGN_IDENTITY)" --options runtime --timestamp $(APP_BUNDLE)

clean-build:
	rm -rf $(BUILD_PATH)

clean: clean-build
	rm -f $(OSAX_SRC)

# The menu and the settings window are Swift. They become one object that is linked into the same binary; the Swift runtime
# is part of macOS.
$(APP_CONTENTS)/MacOS/$(APP_NAME): $(YABAI_SRC) $(APP_SRC) ./src/app.h
	mkdir -p $(APP_CONTENTS)/MacOS
	xcrun swiftc $(APP_SRC) $(APP_FLAGS) -g -swift-version 6 -parse-as-library -wmo -module-name YabaiPlusApp -import-objc-header ./src/app.h -target arm64-apple-macosx27.0 -emit-object -o $(APP_OBJECT)
	xcrun clang $(YABAI_SRC) $(APP_OBJECT) $(BUILD_FLAGS) $(CLI_FLAGS) $(FRAMEWORK_PATH) $(FRAMEWORK) -L$(shell xcrun --show-sdk-path)/usr/lib/swift -Wl,-rpath,/usr/lib/swift -o $@
	rm -rf $(APP_OBJECT) $@.dSYM

# The command. It links nothing but the C library: each library more makes every key binding slower.
$(APP_CONTENTS)/MacOS/$(NAME): ./src/client.c ./src/client.h
	mkdir -p $(APP_CONTENTS)/MacOS
	xcrun clang ./src/client.c -std=c11 -Wall -Wextra -O2 -mmacosx-version-min=27.0 -arch arm64 -o $@

$(APP_CONTENTS)/Info.plist: $(INFO_PLIST) $(ASSET_PATH)/AppIcon.icns LICENSE.txt ./src/yabai.c
	mkdir -p $(APP_CONTENTS)/Resources
	cp $(ASSET_PATH)/AppIcon.icns $(DOC_PATH)/$(NAME).1 LICENSE.txt $(APP_CONTENTS)/Resources/
	cp $(INFO_PLIST) $@
	plutil -replace CFBundleShortVersionString -string $(VERSION) $@
	plutil -replace CFBundleVersion -string $(VERSION) $@
