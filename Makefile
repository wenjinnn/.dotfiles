HOSTNAME = $(if $(host),$(host),$(shell hostname))
USER = $(if $(user),$(user),$(shell whoami))
LOCAL_HOST = $(shell hostname)
REMOTE = $(if $(and $(host),$(filter-out $(LOCAL_HOST),$(host))),1,0)
TARGET_HOST = $(if $(target),$(target),$(HOSTNAME))
SSH_TARGET = $(USER)@$(TARGET_HOST)
SUDO = $(if $(askpass),sudo -A,sudo)
ifeq ($(REMOTE),1)
all:
	$(MAKE) system
	$(MAKE) home
home:
	@set -eu; \
	generation=$$(nix build --keep-going --no-link --print-out-paths '.#homeConfigurations."$(USER)@$(HOSTNAME)".activationPackage'); \
	nix copy --to "ssh://$(SSH_TARGET)" "$$generation"; \
	ssh "$(SSH_TARGET)" "mkdir -p ~/.local/state/nix/profiles && nix-env --profile ~/.local/state/nix/profiles/home-manager --set '$$generation' && HOME_MANAGER_BACKUP_EXT=backup '$$generation/activate' --driver-version 1"
system:
	$(SUDO) nixos-rebuild switch --flake .#$(HOSTNAME) --target-host $(SSH_TARGET) --sudo --keep-going --no-reexec
else
all:
	$(SUDO) nixos-rebuild switch --flake .#$(HOSTNAME) --keep-going && home-manager switch --flake .#$(USER)@$(HOSTNAME) -b backup --keep-going
home:
	home-manager switch --flake .#$(USER)@$(HOSTNAME) -b backup --keep-going
system:
	$(SUDO) nixos-rebuild switch --flake .#$(HOSTNAME) --keep-going
endif
