# This is your system's configuration file.
# Use this to configure your system environment (it replaces /etc/nixos/configuration.nix)
{
  inputs,
  me,
  outputs,
  lib,
  config,
  pkgs,
  ...
}:
{
  # You can import other NixOS modules here
  imports = [
    (outputs.nixosModules.k3s {
      role = "agent";
      serverAddr = "https://nixos:6443";
      moreExtraFlags = [ "--node-label=longhorn.io/only=true" ];
    })
    # If you want to use modules your own flake exports (from modules/nixos):
    inputs.nixos-wsl.nixosModules.default
    ../../configuration.nix
    outputs.nixosModules.mail
    outputs.nixosModules.rex

    # Or modules from other flakes (such as nixos-hardware):
    # inputs.hardware.nixosModules.common-cpu-amd
    # inputs.hardware.nixosModules.common-ssd

    # You can also split up your configuration and import pieces of it here:
    # ./users.nix
  ];

  nix.settings.substituters = [
    "ssh://wenjin@nixos?priority=0&trusted=true"
    "ssh://wenjin@nixos-minidesk?priority=0&trusted=true"
  ];

  services.openssh = {
    ports = [
      2222
    ];
  };
  boot.kernelModules = [
    "modprobe"
    "br_netfilter"
  ];

  virtualisation.docker.rootless.daemon.settings = {
    insecure-registries = [ "192.168.1.217:8082" ];
  };

  networking = {
    firewall.enable = false;
    hostName = "nixos-wsl";
  };

  # Require password for sudo (nixos-wsl defaults to NOPASSWD)
  security.sudo.wheelNeedsPassword = true;

  # Needed for home-manager dconf activation (stylix, etc.)
  programs.dconf.enable = true;

  # setuid fusermount3 so non-root rclone/sshfs FUSE mounts work (WSL2)
  programs.fuse.enable = true;

  wsl = {
    enable = true;
    defaultUser = "${me.username}";
    startMenuLaunchers = true;
    useWindowsDriver = true;
  };
}
