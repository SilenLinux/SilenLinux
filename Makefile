.DEFAULT_GOAL := help

.PHONY: iso nvidia-iso nvidia-iso-legacy kernel bootstrap spk packages clean distclean help
.PHONY: _iso _nvidia-iso _nvidia-iso-legacy _kernel _kernel-selected _bootstrap _spk _packages _env _clean _distclean

export JOBS VERSION REBUILD STAGE
SILEN_DEV_IMAGE ?= localhost/silen-dev:trixie
export SILEN_DEV_IMAGE
export SILEN_DEFAULT_DEV_IMAGE := localhost/silen-dev:trixie

editions := umbriel niri hyprland
edition := $(filter $(editions),$(MAKECMDGOALS))
ifneq ($(word 2,$(edition)),)
$(error Select one desktop: umbriel, niri or hyprland)
endif
nvidia_goals := $(filter nvidia-iso nvidia-iso-legacy,$(MAKECMDGOALS))
iso_goals := $(filter iso iso-umbriel iso-niri iso-hyprland,$(MAKECMDGOALS))
ifneq ($(nvidia_goals),)
ifneq ($(iso_goals),)
$(error Build one image at a time)
endif
endif
.PHONY: $(editions) $(addprefix iso-,$(editions))
# An edition word on an NVIDIA goal selects that desktop. On its own it
# selects the standard ISO, as in `make iso hyprland`.
ifneq ($(nvidia_goals),)
$(editions):
	@:
else
$(editions): iso
endif

iso $(addprefix iso-,$(editions)):
	+@flock . $(MAKE) --no-print-directory _iso profile=$(if $(filter iso,$@),$(or $(edition),standard),$(@:iso-%=%))

nvidia-iso nvidia-iso-legacy:
	+@flock . $(MAKE) --no-print-directory _$@ edition=$(or $(edition),cosmic)

kernel bootstrap spk packages clean distclean:
	+@flock . $(MAKE) --no-print-directory _$@

_iso: profile = standard
_nvidia-iso: profile = nvidia
_nvidia-iso-legacy: profile = nvidia-legacy

_iso _nvidia-iso _nvidia-iso-legacy: _kernel-selected
	./bootstrap/firmware.sh wifi
	./bootstrap/firmware.sh graphics
	./bootstrap/environment.sh run ./bootstrap/bootstrap.sh
	./bootstrap/environment.sh run ./iso/build.sh $(profile) $(edition)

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
	  'make iso                Build the standard COSMIC live ISO' \
	  'make iso umbriel        Build Silen Umbriel (also iso-umbriel)' \
	  'make iso niri           Build Silen Niri (also iso-niri)' \
	  'make iso hyprland       Build Silen Hyprland (also iso-hyprland)' \
	  'make nvidia-iso         Build the COSMIC live ISO with NVIDIA 610' \
	  'make nvidia-iso niri    Build the Niri live ISO with NVIDIA 610' \
	  'make nvidia-iso umbriel Build the Umbriel live ISO with NVIDIA 610' \
	  'make nvidia-iso hyprland' \
	  '                       Build the Hyprland live ISO with NVIDIA 610' \
	  'make nvidia-iso-legacy  Build the COSMIC live ISO with NVIDIA 580' \
	  'make nvidia-iso-legacy hyprland' \
	  '                       Build the Hyprland live ISO with NVIDIA 580' \
	  'Images land in their own out/ directory, such as out/silen-iso-umbriel/' \
	  'or out/nvidia-legacy-niri/. The live root password is 2010.' \
	  'make kernel             Build the latest stable kernel, or set VERSION' \
	  'make bootstrap          Build the independent toolchain and base' \
	  'make spk                Build SPK from the pinned submodule' \
	  'make packages           Build packages with a verified Silen build image' \
	  'make clean              Remove temporary build files and obsolete images' \
	  'make distclean          Remove all generated files under out/' \
	  'make help               Show this list' \
	  '' 'Set JOBS to control parallel compilation or REBUILD=1 to rebuild Linux.'
