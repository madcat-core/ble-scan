.PHONY: build install clean app

BIN = ble-scan
PREFIX ?= /usr/local/bin
APP_DIR = BLEScan.app/Contents

build:
	swift build -c release

install: build
	cp .build/release/$(BIN) $(PREFIX)/$(BIN)

# Build a .app bundle (needed for Bluetooth permission on macOS)
app: build
	mkdir -p $(APP_DIR)/MacOS
	cp .build/release/$(BIN) $(APP_DIR)/MacOS/BLEScan
	@if [ ! -f $(APP_DIR)/Info.plist ]; then \
		printf '<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0">\n<dict>\n\t<key>CFBundleIdentifier</key>\n\t<string>dev.saiden.blescan</string>\n\t<key>CFBundleName</key>\n\t<string>BLEScan</string>\n\t<key>CFBundleExecutable</key>\n\t<string>BLEScan</string>\n\t<key>CFBundlePackageType</key>\n\t<string>APPL</string>\n\t<key>LSUIElement</key>\n\t<true/>\n\t<key>NSBluetoothAlwaysUsageDescription</key>\n\t<string>Scanning for nearby BLE devices</string>\n</dict>\n</plist>\n' > $(APP_DIR)/Info.plist; \
	fi
	@echo "Built BLEScan.app — double-click or: open BLEScan.app"

clean:
	swift package clean
	rm -rf BLEScan.app
