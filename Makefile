APP = build/Timetracker.app

.PHONY: build app install run test clean

build:
	swift build

app:
	./scripts/bundle.sh

install: app
	rm -rf /Applications/Timetracker.app
	cp -R $(APP) /Applications/
	@echo "Installed to /Applications/Timetracker.app"

run: app
	open $(APP)

# The Command Line Tools ship the Swift Testing macro plugin in a subfolder the compiler
# does not search by default; with full Xcode selected the extra flag is harmless.
TESTING_PLUGINS = $(shell xcode-select -p)/usr/lib/swift/host/plugins/testing

test:
	swift test $(if $(wildcard $(TESTING_PLUGINS)),-Xswiftc -plugin-path -Xswiftc $(TESTING_PLUGINS))

clean:
	rm -rf .build build
