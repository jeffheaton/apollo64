PYTHON ?= python3
VICE ?= x64sc
TASS_VERSION := 1.60.3243
TASS_DIR := .tools/64tass-$(TASS_VERSION)
TASS ?= $(TASS_DIR)/64tass
TASS_SHA256 := 293d07eee73e0c6053fed60b65ed6f0559c7266f703b8ded92b25f2817c50ac8

.PHONY: all test classic smoke integrity stability correctness y2k run

# Refresh the distribution disk, even if an emulator has written to it.
all:
	mkdir -p build
	"$(TASS)" -q --cbm-prg -Wall -Werror --labels=build/interface.lbl -o build/interface.prg src/interface.asm
	"$(TASS)" -q --cbm-prg -Wall -Werror --labels=build/punter.lbl -o build/punter.prg src/punter.asm
	$(PYTHON) -m tools.build

# A local, pinned toolchain. Set TASS=64tass to use an existing installation.
ifeq ($(TASS),$(TASS_DIR)/64tass)
all: $(TASS_DIR)/64tass
endif

$(TASS_DIR)/64tass:
	mkdir -p .tools
	curl -fLsS --retry 3 https://deb.debian.org/debian/pool/main/6/64tass/64tass_$(TASS_VERSION).orig.tar.xz -o .tools/64tass.tar.xz
	echo "$(TASS_SHA256)  .tools/64tass.tar.xz" | shasum -a 256 -c -
	tar -xf .tools/64tass.tar.xz -C .tools
	$(MAKE) -C $(TASS_DIR)

test: all
	$(PYTHON) -m unittest discover -s tests -v

classic: test
	$(PYTHON) -m tools.classic

smoke: all
	$(PYTHON) -m tools.smoke "$(VICE)"

integrity: all
	$(PYTHON) -m tools.integrity "$(VICE)"

stability: all
	$(PYTHON) -m tools.stability "$(VICE)"

correctness: all
	$(PYTHON) -m tools.correctness "$(VICE)"

y2k: all
	$(PYTHON) -m tools.y2k "$(VICE)"

# Each session gets its own writable disk, safe from subsequent builds.
run: all
	@set -e; command -v "$(VICE)" >/dev/null || { echo "Install VICE or set VICE=/path/to/x64sc"; exit 1; }; \
	dir=$$(mktemp -d build/session.XXXXXX); \
	cp build/apollo64.d64 "$$dir/apollo64.d64"; \
	echo "Session disk: $$dir/apollo64.d64"; \
	"$(VICE)" -ntsc -autostart "$$dir/apollo64.d64"
