HOSTNAME = $(if $(host),$(host),$(shell hostname))
USER = $(if $(user),$(user),$(shell whoami))
TARGET_HOST = $(if $(target),$(target),$(HOSTNAME))
SSH_TARGET = $(USER)@$(TARGET_HOST)
SUDO = $(if $(askpass),sudo -A,sudo)
all:
	$(SUDO) nixos-rebuild switch --flake .#$(HOSTNAME) && home-manager switch --flake .#$(USER)@$(HOSTNAME) -b backup
home:
	home-manager switch --flake .#$(USER)@$(HOSTNAME) -b backup
# Example: make home-deploy host=rpi5 target=192.168.1.2
home-deploy:
	@set -eu; \
	generation=$$(nix build --no-link --print-out-paths '.#homeConfigurations."$(USER)@$(HOSTNAME)".activationPackage'); \
	nix copy --to "ssh://$(SSH_TARGET)" "$$generation"; \
	ssh "$(SSH_TARGET)" "mkdir -p ~/.local/state/nix/profiles && nix-env --profile ~/.local/state/nix/profiles/home-manager --set '$$generation' && HOME_MANAGER_BACKUP_EXT=backup '$$generation/activate' --driver-version 1"
system:
	$(SUDO) nixos-rebuild switch --flake .#$(HOSTNAME)
