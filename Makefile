GODOT_VERSION := 4.7.2-stable
GODOT_TEMPLATE_DIR_VER := 4.7.2.stable
GODOT_DIR_NAME := Godot_v$(GODOT_VERSION)_linux.x86_64
GODOT_BIN_NAME := Godot_v$(GODOT_VERSION)_linux.x86_64
GODOT_ZIP := $(GODOT_DIR_NAME).zip
GODOT_URL := https://github.com/godotengine/godot/releases/download/$(GODOT_VERSION)/$(GODOT_ZIP)
GODOT_TEMPLATES_TPZ := Godot_v$(GODOT_VERSION)_export_templates.tpz
GODOT_TEMPLATES_URL := https://github.com/godotengine/godot/releases/download/$(GODOT_VERSION)/$(GODOT_TEMPLATES_TPZ)
XDG_DATA := $(if $(XDG_DATA_HOME),$(XDG_DATA_HOME),$(HOME)/.local/share)
TEMPLATES_DIR := $(XDG_DATA)/godot/export_templates/$(GODOT_TEMPLATE_DIR_VER)

LOCAL_GODOT := ./.tools/godot/$(GODOT_BIN_NAME)
TMP_GODOT := /tmp/godot/$(GODOT_BIN_NAME)
PROJECT_DIR := godot
DIST_LINUX := dist/linux
DIST_WINDOWS := dist/windows
MINGW_CXX := x86_64-w64-mingw32-g++

# Resolve Godot binary: explicit GODOT=... > ./.tools > /tmp/godot > system PATH
ifndef GODOT
  ifneq ($(wildcard $(LOCAL_GODOT)),)
    GODOT := $(LOCAL_GODOT)
  else ifneq ($(wildcard $(TMP_GODOT)),)
    GODOT := $(TMP_GODOT)
  else ifneq ($(shell command -v godot4 2>/dev/null),)
    GODOT := $(shell command -v godot4)
  else ifneq ($(shell command -v godot 2>/dev/null),)
    GODOT := $(shell command -v godot)
  else
    GODOT := $(LOCAL_GODOT)
  endif
endif

.PHONY: run editor test setup import gdext gdext-win export-templates build-linux build-windows build-all bake clean help

help:
	@echo "Targets:"
	@echo "  make run                    - Ensure Godot 4.7.2 is installed and launch the game (Vulkan Forward+)"
	@echo "  make editor                 - Open the project in Godot 4.7.2 Editor"
	@echo "  make test                   - Run headless unit & scene tests inside Godot 4.7.2"
	@echo "  make gdext                  - Rebuild native C++17 GDExtension for Linux (.so)"
	@echo "  make gdext-win              - Cross-compile native C++17 GDExtension for Windows (.dll via mingw-w64)"
	@echo "  make export-templates       - Download official Godot $(GODOT_VERSION) Linux & Windows export templates"
	@echo "  make build-linux            - Compile standalone Linux game directory -> $(DIST_LINUX)/"
	@echo "  make build-windows          - Compile standalone Windows game directory -> $(DIST_WINDOWS)/"
	@echo "  make build-all              - Compile both Linux and Windows game directories -> dist/"
	@echo "  make bake CSGO_DIR=/path    - Re-bake all 4 HD .csgomap files (world + ALL static props) from local csgo/"
	@echo "  make setup                  - Download Godot 4.7.2 into ./.tools/godot and import project"
	@echo "  make clean                  - Remove cached .godot import artifacts"

$(LOCAL_GODOT):
	@echo "[setup] Downloading Godot $(GODOT_VERSION)..."
	@mkdir -p .tools/godot
	@curl -fSL "$(GODOT_URL)" -o ".tools/godot/$(GODOT_ZIP)"
	@unzip -q -o ".tools/godot/$(GODOT_ZIP)" -d ".tools/godot"
	@rm -f ".tools/godot/$(GODOT_ZIP)"
	@chmod +x "$(LOCAL_GODOT)"
	@echo "[setup] Installed at $(LOCAL_GODOT)"

ensure-godot:
	@if [ ! -x "$(GODOT)" ] && ! command -v "$(GODOT)" >/dev/null 2>&1; then \
		$(MAKE) $(LOCAL_GODOT); \
	fi

export-templates:
	@if [ -f "$(TEMPLATES_DIR)/linux_release.x86_64" ] && [ -f "$(TEMPLATES_DIR)/windows_release_x86_64.exe" ]; then \
		echo "[templates] Godot $(GODOT_TEMPLATE_DIR_VER) export templates already installed at $(TEMPLATES_DIR)"; \
	else \
		echo "[templates] Downloading Godot $(GODOT_VERSION) export templates (~800MB)..."; \
		mkdir -p .tools "$(TEMPLATES_DIR)"; \
		curl -fSL "$(GODOT_TEMPLATES_URL)" -o ".tools/$(GODOT_TEMPLATES_TPZ)"; \
		unzip -q -o -j ".tools/$(GODOT_TEMPLATES_TPZ)" "templates/*" -d "$(TEMPLATES_DIR)"; \
		rm -f ".tools/$(GODOT_TEMPLATES_TPZ)"; \
		echo "[templates] Installed in $(TEMPLATES_DIR)"; \
	fi

import: ensure-godot
	@"$(GODOT)" --headless --import --path "$(PROJECT_DIR)" || test -f "$(PROJECT_DIR)/.godot/global_script_class_cache.cfg"

setup: $(LOCAL_GODOT)
	@"$(GODOT)" --headless --import --path "$(PROJECT_DIR)" || test -f "$(PROJECT_DIR)/.godot/global_script_class_cache.cfg"

run: ensure-godot
	@if [ ! -f "$(PROJECT_DIR)/.godot/global_script_class_cache.cfg" ]; then \
		"$(GODOT)" --headless --import --path "$(PROJECT_DIR)" || test -f "$(PROJECT_DIR)/.godot/global_script_class_cache.cfg"; \
	fi
	@"$(GODOT)" --path "$(PROJECT_DIR)" --rendering-driver vulkan --rendering-method forward_plus

editor: ensure-godot
	@"$(GODOT)" --editor --path "$(PROJECT_DIR)" --rendering-driver vulkan --rendering-method forward_plus

test: ensure-godot
	@if [ ! -f "$(PROJECT_DIR)/.godot/global_script_class_cache.cfg" ]; then \
		"$(GODOT)" --headless --import --path "$(PROJECT_DIR)" || test -f "$(PROJECT_DIR)/.godot/global_script_class_cache.cfg"; \
	fi
	@"$(GODOT)" --headless --path "$(PROJECT_DIR)" -s res://tests/run_tests.gd

gdext:
	@mkdir -p $(PROJECT_DIR)/addons/csgo_bsp/bin
	@g++ -O3 -std=c++17 -Wall -Wextra -Wno-unused-parameter -fPIC -shared \
		-I$(PROJECT_DIR)/gdext/csgo_bsp/include -I$(PROJECT_DIR)/gdext/csgo_bsp/src \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/source_vpk.cpp \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/source_bsp.cpp \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/csgomap_io.cpp \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/gdext_entry.cpp \
		-o $(PROJECT_DIR)/addons/csgo_bsp/bin/libcsgo_bsp.linux.x86_64.so -ldl
	@echo "[gdext] Built $(PROJECT_DIR)/addons/csgo_bsp/bin/libcsgo_bsp.linux.x86_64.so"

gdext-win:
	@if ! command -v $(MINGW_CXX) >/dev/null 2>&1; then \
		echo "[gdext-win] ERROR: $(MINGW_CXX) not found."; \
		echo "Install MinGW-w64 cross-compiler first:"; \
		echo "  Ubuntu/Debian: sudo apt install g++-mingw-w64-x86-64"; \
		echo "  Arch:          sudo pacman -S mingw-w64-gcc"; \
		echo "  Fedora:        sudo dnf install mingw64-gcc-c++"; \
		exit 1; \
	fi
	@mkdir -p $(PROJECT_DIR)/addons/csgo_bsp/bin
	@$(MINGW_CXX) -O3 -std=c++17 -Wall -Wextra -Wno-unused-parameter -shared -static -static-libgcc -static-libstdc++ \
		-I$(PROJECT_DIR)/gdext/csgo_bsp/include -I$(PROJECT_DIR)/gdext/csgo_bsp/src \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/source_vpk.cpp \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/source_bsp.cpp \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/csgomap_io.cpp \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/gdext_entry.cpp \
		-o $(PROJECT_DIR)/addons/csgo_bsp/bin/libcsgo_bsp.windows.x86_64.dll
	@echo "[gdext-win] Built $(PROJECT_DIR)/addons/csgo_bsp/bin/libcsgo_bsp.windows.x86_64.dll"

build-linux: ensure-godot gdext export-templates
	@if [ ! -f "$(PROJECT_DIR)/.godot/global_script_class_cache.cfg" ]; then \
		"$(GODOT)" --headless --import --path "$(PROJECT_DIR)" || test -f "$(PROJECT_DIR)/.godot/global_script_class_cache.cfg"; \
	fi
	@rm -rf "$(DIST_LINUX)"
	@mkdir -p "$(DIST_LINUX)"
	@"$(GODOT)" --headless --path "$(PROJECT_DIR)" --export-release "Linux" "../$(DIST_LINUX)/CSGO_HvH_Sandbox.x86_64"
	@cp -f "$(PROJECT_DIR)/addons/csgo_bsp/bin/libcsgo_bsp.linux.x86_64.so" "$(DIST_LINUX)/"
	@printf '#!/usr/bin/env bash\nDIR="$$(cd "$$(dirname "$$0")" && pwd)"\nexec "$$DIR/CSGO_HvH_Sandbox.x86_64" --rendering-driver vulkan --rendering-method forward_plus "$$@"\n' > "$(DIST_LINUX)/run.sh"
	@chmod +x "$(DIST_LINUX)/CSGO_HvH_Sandbox.x86_64" "$(DIST_LINUX)/run.sh"
	@echo "[build-linux] Standalone Linux directory ready at $(DIST_LINUX)/"
	@ls -lh "$(DIST_LINUX)"

build-windows: ensure-godot gdext-win export-templates
	@if [ ! -f "$(PROJECT_DIR)/.godot/global_script_class_cache.cfg" ]; then \
		"$(GODOT)" --headless --import --path "$(PROJECT_DIR)" || test -f "$(PROJECT_DIR)/.godot/global_script_class_cache.cfg"; \
	fi
	@rm -rf "$(DIST_WINDOWS)"
	@mkdir -p "$(DIST_WINDOWS)"
	@"$(GODOT)" --headless --path "$(PROJECT_DIR)" --export-release "Windows Desktop" "../$(DIST_WINDOWS)/CSGO_HvH_Sandbox.exe"
	@cp -f "$(PROJECT_DIR)/addons/csgo_bsp/bin/libcsgo_bsp.windows.x86_64.dll" "$(DIST_WINDOWS)/"
	@printf '@echo off\r\nstart "" "%%~dp0CSGO_HvH_Sandbox.exe" --rendering-driver vulkan --rendering-method forward_plus %%*\r\n' > "$(DIST_WINDOWS)/run.bat"
	@echo "[build-windows] Standalone Windows directory ready at $(DIST_WINDOWS)/"
	@ls -lh "$(DIST_WINDOWS)"

build-all: build-linux build-windows
	@echo "[build-all] Both Linux ($(DIST_LINUX)/) and Windows ($(DIST_WINDOWS)/) builds are ready."

bake:
	@if [ -z "$(CSGO_DIR)" ]; then \
		echo "Usage: make bake CSGO_DIR=\"/path/to/Counter-Strike Global Offensive/csgo\""; \
		exit 1; \
	fi
	@mkdir -p .tools $(PROJECT_DIR)/assets/maps
	@g++ -O3 -std=c++17 -Wall -Wextra -Wno-unused-parameter \
		-I$(PROJECT_DIR)/gdext/csgo_bsp/src \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/source_vpk.cpp \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/source_bsp.cpp \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/csgomap_io.cpp \
		$(PROJECT_DIR)/gdext/csgo_bsp/src/csgo_map_baker.cpp \
		-o .tools/csgo_map_baker -ldl
	@.tools/csgo_map_baker "$(CSGO_DIR)" "$(PROJECT_DIR)/assets/maps"

clean:
	@rm -rf "$(PROJECT_DIR)/.godot"
