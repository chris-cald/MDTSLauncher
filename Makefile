APP_NAME := MDTSLauncher
BUNDLE := outputs/$(APP_NAME).app
EXECUTABLE := MDTSLauncher
BUILD_DIR := work/build

.PHONY: all app clean register open-test test package

all: app

app:
	mkdir -p "$(BUNDLE)/Contents/MacOS" "$(BUNDLE)/Contents/Resources" "$(BUILD_DIR)"
	CLANG_MODULE_CACHE_PATH="$(CURDIR)/$(BUILD_DIR)/clang-module-cache" \
		SWIFT_MODULE_CACHE_PATH="$(CURDIR)/$(BUILD_DIR)/swift-module-cache" \
		swiftc -O -framework AppKit -framework CoreServices Sources/MDTSLauncherCore/*.swift Sources/MDTSLauncher/main.swift -o "$(BUNDLE)/Contents/MacOS/$(EXECUTABLE)"
	cp Resources/Info.plist "$(BUNDLE)/Contents/Info.plist"
	touch "$(BUNDLE)"

test:
	mkdir -p "$(BUILD_DIR)/clang-module-cache"
	CLANG_MODULE_CACHE_PATH="$(CURDIR)/$(BUILD_DIR)/clang-module-cache" \
		SWIFT_MODULE_CACHE_PATH="$(CURDIR)/$(BUILD_DIR)/swift-module-cache" \
		swiftc Sources/MDTSLauncherCore/*.swift Tests/ManualCoreTests/main.swift -o "$(BUILD_DIR)/MDTSLauncherCoreTests"
	"$(BUILD_DIR)/MDTSLauncherCoreTests"

package: app
	cd outputs && zip -r -X MDTSLauncher.zip MDTSLauncher.app

register: app
	/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$(CURDIR)/$(BUNDLE)"

open-test: app
	open "$(BUNDLE)"

clean:
	rm -rf "$(BUILD_DIR)" "$(BUNDLE)"
