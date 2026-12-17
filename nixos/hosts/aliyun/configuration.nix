{
  modulesPath,
  config,
  lib,
  outputs,
  pkgs,
  me,
  ...
}:
let
  rawHeadscaleSettings = config.services.headscale.settings;
  rawDerp = rawHeadscaleSettings.derp;
  rawOidc = rawHeadscaleSettings.oidc;
  headscaleSettings =
    lib.removeAttrs rawHeadscaleSettings [
      "disable_check_updates"
      "ip_prefixes"
      "tls_letsencrypt_cache_dir"
      "tls_letsencrypt_challenge_type"
      "tls_letsencrypt_hostname"
      "tls_letsencrypt_listen"
    ]
    // {
      check_updates = false;
      prefixes = {
        v4 = builtins.elemAt rawHeadscaleSettings.ip_prefixes 0;
        v6 = builtins.elemAt rawHeadscaleSettings.ip_prefixes 1;
      };
      derp =
        lib.removeAttrs rawDerp [
          "auto_update_enabled"
          "update_frequency"
        ]
        // {
          server = lib.removeAttrs rawDerp.server [
            "auto_update_enabled"
            "automatically_add_embedded_derp_region"
          ];
        };
      oidc = lib.removeAttrs rawOidc [ "allowed_users" ] // {
        allowed_emails = rawOidc.allowed_users or [ ];
      };
    };
  headscaleConfig = (pkgs.formats.yaml { }).generate "headscale.yaml" headscaleSettings;
in
{
  imports = with outputs.nixosModules; [
    (modulesPath + "/installer/scan/not-detected.nix")
    (modulesPath + "/profiles/qemu-guest.nix")
    ./disk-config.nix
    (headscale {
      inherit config me;
      domain = me.domain;
    })
    firewall
    sops
    tailscale
    docker
  ];

  nixpkgs.overlays = [ outputs.overlays.modifications ];

  sops.secrets.HEADSCALE_ACMEDNS_CONFIG = { };
  services.headscale.settings.dns = {
    certificates = {
      enabled = true;
      zone = me.domain;
    };
    challenge.provider = {
      name = "acmedns";
      config = "file:\${CREDENTIALS_DIRECTORY}/acmedns-config";
    };
  };
  systemd.services.headscale = {
    script = lib.mkForce ''
      ${lib.optionalString (config.services.headscale.settings.database.postgres.password_file != null) ''
        export HEADSCALE_DATABASE_POSTGRES_PASS="$(head -n1 ${lib.escapeShellArg config.services.headscale.settings.database.postgres.password_file})"
      ''}

      exec ${lib.getExe config.services.headscale.package} serve --config ${headscaleConfig}
    '';
    serviceConfig.LoadCredential = [
      "acmedns-config:${config.sops.secrets.HEADSCALE_ACMEDNS_CONFIG.path}"
    ];
  };
  environment.etc."headscale/config.yaml".source = lib.mkForce headscaleConfig;

  boot.kernelModules = [
    "modprobe"
    "br_netfilter"
  ];
  boot.loader.grub = {
    # no need to set devices, disko will add all devices that have a EF02 partition to the list already
    # devices = [ ];
    efiSupport = true;
    efiInstallAsRemovable = true;
  };
  services = {
    openssh.enable = true;
    tailscale.useRoutingFeatures = "both";
  };

  environment.systemPackages = map lib.lowPrio [
    pkgs.curl
    pkgs.gitMinimal
  ];

  users.users.root.openssh.authorizedKeys.keys = [
    # change this to your ssh key
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOpMRzF5l2trX2SwRxYn4KcSahIKVbU+T+Li+IE5qMIw wenjin@nixos-wsl"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEtBUbTuGD34mJCUZp7hIFuDR9kACg4y8iWhjAPB5R66 wenjin@nixos"
  ];

  networking.hostName = "nixos-aliyun";

  zramSwap = {
    enable = true;
    memoryPercent = 50;
    algorithm = "zstd";
  };

  system.stateVersion = "24.11";
}
