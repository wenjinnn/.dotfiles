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
  ibusPackage = config.i18n.inputMethod.package;
  steamSession = pkgs.writeShellScript "minidesk-steam-session" ''
    set -uo pipefail

    export XDG_RUNTIME_DIR="/run/user/$(id -u)"
    export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"

    ${ibusPackage}/bin/ibus-daemon --xim --panel=disable &
    ibus_pid=$!
    cleanup() {
      kill "$ibus_pid" 2>/dev/null || true
      wait "$ibus_pid" 2>/dev/null || true
    }
    trap cleanup EXIT

    ibus_ready=0
    for _ in {1..50}; do
      if ${ibusPackage}/bin/ibus list-engine --name-only 2>/dev/null | ${pkgs.gnugrep}/bin/grep -Fxq pinyin; then
        ibus_ready=1
        break
      fi
      ${pkgs.coreutils}/bin/sleep 0.1
    done
    if [ "$ibus_ready" -ne 1 ]; then
      echo "IBus pinyin engine did not become ready; refusing to start Steam" >&2
      exit 1
    fi

    export QT_IM_MODULE=ibus
    export XMODIFIERS=@im=ibus
    export SDL_IM_MODULE=ibus
    export GLFW_IM_MODULE=ibus
    ${config.programs.steam.package}/bin/steam -pipewire-dmabuf -gamepadui -steamdeck -steamos3
  '';
  steamLauncher = pkgs.writeShellScript "minidesk-steam" ''
    set -o pipefail
    ${pkgs.gamescope}/bin/gamescope \
      --prefer-vk-device 1002:747e \
      --hdr-enabled --hdr-itm-enabled -f -O HDMI-A-1 --mangoapp --rt --steam --force-grab-cursor \
      -- ${steamSession} 2>&1 | \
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
    strata
    rex
    (k3s {
      serverAddr = "https://nixos.ts.wenjin.me:6443";
    })
  ]);

  networking.hostName = "nixos-minidesk";
  networking.networkmanager.enable = true;

  i18n.inputMethod = {
    enable = true;
    type = "ibus";
    ibus.engines = [ pkgs.ibus-engines.pinyin ];
  };

  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "ahci"
    "uas"
    "sd_mod"
  ];
  boot.kernelModules = [
    "kvm-amd"
    "ntsync"
  ];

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
        hostName = "nixos-rpi5";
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
