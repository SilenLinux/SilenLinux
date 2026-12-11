.DEFAULT_GOAL := help

.PHONY: iso nvidia-iso nvidia-iso-legacy kernel bootstrap spk packages clean distclean help
.PHONY: _iso _kernel _kernel-selected _bootstrap _spk _packages _env _clean _distclean

export JOBS VERSION REBUILD STAGE
SILEN_DEV_IMAGE ?= localhost/silen-dev:trixie
export SILEN_DEV_IMAGE
export SILEN_DEFAULT_DEV_IMAGE := localhost/silen-dev:trixie

iso kernel bootstrap spk packages clean distclean:
	+@flock . $(MAKE) --no-print-directory _$@

nvidia-iso nvidia-iso-legacy:
	@printf '%s\n' "The $@ profile requires NVIDIA and COSMIC packages that are still pending." >&2
	@exit 1

_iso: _kernel-selected
	./bootstrap/firmware.sh wifi
	./bootstrap/firmware.sh graphics
	./bootstrap/environment.sh run ./bootstrap/bootstrap.sh
	./bootstrap/environment.sh run ./iso/build.sh

_kernel-selected: _spk
	./bootstrap/environment.sh run ./kernel/build.sh selected

_kernel: _spk
	./bootstrap/environment.sh run ./kernel/build.sh latest

ifeq ($(filter $(STAGE),cross-binutils cross-gcc),)
_bootstrap: _kernel-selected
else
_bootstrap: _env
endif
_bootstrap:
	./bootstrap/environment.sh run ./bootstrap/bootstrap.sh "$${STAGE:-all}"

_spk: _env
	./bootstrap/packages.sh spk

_packages: _spk
	./bootstrap/packages.sh packages

_env:
	./bootstrap/environment.sh prepare

_clean _distclean:
	./bootstrap/environment.sh $(patsubst _%,%,$@)

help:
	@printf '%s\n' \
	  'make iso                Build the standard live ISO' \
	  'make nvidia-iso         Build the live ISO with NVIDIA 610 (pending)' \
	  'make nvidia-iso-legacy  Build the live ISO with NVIDIA 580 (pending)' \
	  'make kernel             Build the latest stable kernel, or set VERSION' \
	  'make bootstrap          Build the independent toolchain and base' \
	  'make spk                Build SPK from the pinned submodule' \
	  'make packages           Build packages with a verified Silen build image' \
	  'make clean              Remove temporary build files and obsolete images' \
	  'make distclean          Remove all generated files under out/' \
	  'make help               Show this list' \
	  '' 'Set JOBS to control parallel compilation or REBUILD=1 to rebuild Linux.'
