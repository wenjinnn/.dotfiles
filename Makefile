.DEFAULT_GOAL := all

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
	token_file="$${CACHIX_AUTH_TOKEN_FILE:-/run/secrets/CACHIX_TOKEN}"; \
	[ -r "$$token_file" ] || { echo "Cannot read Cachix token file: $$token_file" >&2; exit 1; }; \
	roots=/run/current-system; \
	home_profile="$$HOME/.local/state/nix/profiles/home-manager"; \
	if [ -e "$$home_profile" ]; then roots="$$roots $$home_profile"; fi; \
	closure=$$(nix path-info --recursive $$roots); \
	package_paths=$$(nix eval --raw .#packages.x86_64-linux --apply 'packages: builtins.concatStringsSep "\n" (map (name: name + "\t" + packages.$${name}.outPath) (builtins.attrNames packages))'); \
	targets=$$(printf '%s\n' "$$package_paths" | while IFS="$$(printf '\t')" read -r name path; do if printf '%s\n' "$$closure" | grep -Fqx "$$path"; then printf ' .#packages.x86_64-linux.%s' "$$name"; fi; done); \
	if [ -z "$$targets" ]; then echo "No exported packages found in active system/home closures"; exit 0; fi; \
	printf 'Caching referenced packages:%s\n' "$$targets"; \
	paths=$$(nix build --no-link --print-out-paths $$targets); \
	printf '%s\n' "$$paths" | CACHIX_AUTH_TOKEN="$$(cat "$$token_file")" cachix push --jobs 1 wenjinnn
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
