{
  lib,
  modulesPath,
  outputs,
  pkgs,
  config,
  ...
}:
let
  genshinAagl = pkgs.writeShellScriptBin "genshin-aagl" ''
    exec /run/current-system/sw/bin/anime-game-launcher --run-game "$@"
  '';
  steamLauncher = pkgs.writeShellScript "minidesk-steam" ''
    set -o pipefail
    ${pkgs.gamescope}/bin/gamescope \
      --prefer-vk-device 1002:747e \
      --hdr-enabled --hdr-itm-enabled -f -O HDMI-A-1 --mangoapp --rt --steam --force-grab-cursor \
      -- ${config.programs.steam.package}/bin/steam -pipewire-dmabuf -gamepadui -steamdeck -steamos3 2>&1 | \
      ${pkgs.systemd}/bin/systemd-cat --identifier=minidesk-gamescope
  '';
in
{
  imports = [
    outputs.nixosModules.steam
    outputs.nixosModules.plymouth
    (modulesPath + "/installer/scan/not-detected.nix")
  ]
  ++ (with outputs.nixosModules; [
    bluetooth
    firewall
    systemd-boot
    (k3s {
      serverAddr = "https://nixos.ts.wenjin.me:6443";
    })
  ]);

  networking.hostName = "nixos-minidesk";
  networking.networkmanager.enable = true;

  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "ahci"
    "uas"
    "sd_mod"
  ];
  boot.kernelModules = [ "kvm-amd" ];

  services.hardware.openrgb = {
    enable = true;
    motherboard = "amd";
  };
  boot.loader.efi.canTouchEfiVariables = true;

  # Launch Steam's Gamepad UI directly in Gamescope.
  systemd.services.greetd = {
    after = [ "mihomo.service" ];
    wants = [ "mihomo.service" ];
  };

  services.greetd = {
    enable = true;
    settings = {
      terminal.vt = 1;
      default_session = {
        command = "${steamLauncher}";
        user = "wenjin";
      };
    };
  };

  environment.systemPackages =
    (with pkgs; [
      gnumake
      rsync
      bluetui
    ])
    ++ [ genshinAagl ];

  # Send explicitly marked native ARM builds to the Pi; cross builds stay local.
  nix = {
    distributedBuilds = true;
    buildMachines = [
      {
        hostName = "192.168.1.2";
        system = "aarch64-linux";
        protocol = "ssh-ng";
        sshUser = "wenjin";
        sshKey = "/home/wenjin/.ssh/id_ed25519";
        maxJobs = 1;
        speedFactor = 1;
        supportedFeatures = [ "gccarch-armv8-a" ];
        publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUF0cHNWMnpDNzBmV1JkdmFGcDhUVXRMNUx2TEN1eC9xbWZsMjRKUkVkRWogcm9vdEBuaXhvcy1pbnN0YWxsZXIK";
      }
    ];
    settings.builders-use-substitutes = true;
  };

  # Match the nixos host: use QEMU user-mode emulation to build AArch64 packages for RPi5.
  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  security.sudo.wheelNeedsPassword = false;
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.freedesktop.login1.inhibit-block-sleep" &&
          subject.user == "wenjin") {
        return polkit.Result.YES;
      }
    });
  '';

  systemd.services.k3s.serviceConfig.CPUWeight = 20;

  zramSwap = {
    enable = true;
    memoryPercent = 50;
    algorithm = "zstd";
    priority = 100;
  };

  # Keep background services from the shared workstation profile off this gaming host.
  virtualisation.docker.enable = lib.mkForce false;
  virtualisation.docker.rootless.enable = lib.mkForce false;
  services.ollama.enable = lib.mkForce false;
}
