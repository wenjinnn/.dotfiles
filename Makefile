HOSTNAME = $(if $(host),$(host),$(shell hostname))
USER = $(if $(user),$(user),$(shell whoami))
LOCAL_HOST = $(shell hostname)
REMOTE = $(if $(and $(host),$(filter-out $(LOCAL_HOST),$(host))),1,0)
TARGET_HOST = $(if $(target),$(target),$(HOSTNAME))
SSH_TARGET = $(USER)@$(TARGET_HOST)
SUDO = $(if $(askpass),sudo -A,sudo)
# Keep cache uploads after system/home builds; all runs them once at the end.
CACHE_AFTER ?= 1

.PHONY: cache-packages
ifneq ($(strip $(host)),)
cache-packages:
	@echo "Skipping cache upload because host=$(host) was specified"
else
cache-packages:
	@set -eu; \
	command -v cachix >/dev/null || { echo "Install the cachix CLI first" >&2; exit 1; }; \
	targets=$$(nix eval --raw .#packages.x86_64-linux --apply 'packages: builtins.concatStringsSep " " (map (name: ".#packages.x86_64-linux." + name) (builtins.attrNames packages))'); \
	paths=$$(nix build --no-link --print-out-paths $$targets); \
	printf '%s\n' "$$paths" | cachix push wenjinnn
endif

ifeq ($(REMOTE),1)
all:
	$(MAKE) system CACHE_AFTER=0
	$(MAKE) home CACHE_AFTER=0
	$(MAKE) cache-packages
home:
	@set -eu; \
	generation=$$(nix build --keep-going --no-link --print-out-paths '.#homeConfigurations."$(USER)@$(HOSTNAME)".activationPackage'); \
	nix copy --to "ssh://$(SSH_TARGET)" "$$generation"; \
	ssh "$(SSH_TARGET)" "mkdir -p ~/.local/state/nix/profiles && nix-env --profile ~/.local/state/nix/profiles/home-manager --set '$$generation' && HOME_MANAGER_BACKUP_EXT=backup '$$generation/activate' --driver-version 1"
ifneq ($(CACHE_AFTER),0)
	$(MAKE) cache-packages
endif
system:
	$(SUDO) nixos-rebuild switch --flake .#$(HOSTNAME) --target-host $(SSH_TARGET) --sudo --keep-going --no-reexec
ifneq ($(CACHE_AFTER),0)
	$(MAKE) cache-packages
endif
else
all:
	$(MAKE) system CACHE_AFTER=0
	$(MAKE) home CACHE_AFTER=0
	$(MAKE) cache-packages
home:
	home-manager switch --flake .#$(USER)@$(HOSTNAME) -b backup --keep-going
ifneq ($(CACHE_AFTER),0)
	$(MAKE) cache-packages
endif
system:
	$(SUDO) nixos-rebuild switch --flake .#$(HOSTNAME) --keep-going
ifneq ($(CACHE_AFTER),0)
	$(MAKE) cache-packages
endif
endif
