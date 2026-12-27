{
  role ? "server",
  serverAddr ? null,
  moreExtraFlags ? [ ],
}:
{
  config,
  lib,
  pkgs,
  ...
}:
{

  environment.systemPackages =
    lib.optionals (role == "server") (
      with pkgs;
      [
        openiscsi
        nfs-utils
      ]
    )
    ++ lib.optionals (role == "server" && pkgs.stdenv.hostPlatform.isx86_64) (
      with pkgs;
      [
        k9s
        kubernetes-helm
        kubectl
      ]
    );

  environment.variables = lib.optionalAttrs (role == "server") {
    KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
  };

  services.openiscsi = {
    enable = true;
    name = "${config.networking.hostName}-initiatorhost";
  };

  services.k3s =
    let
      initMachine = serverAddr == null && role == "server";
    in
    {
      enable = true;
      inherit role;
      tokenFile = config.sops.secrets.K3S_TOKEN.path;
      extraFlags = [
        "--flannel-iface=tailscale0"
      ]
      ++ lib.optionals (role == "server") [
        "--write-kubeconfig-mode=644"
        "--write-kubeconfig-group=k3sconfig"
      ]
      ++ moreExtraFlags;
      clusterInit = initMachine;
      manifests = lib.mkIf initMachine {
        traefik-config.source = ./traefik-config.yaml;
        registry.source = ./registry-deploy.yaml;
      };
      autoDeployCharts = {
        longhorn = {
          repo = "https://charts.longhorn.io";
          version = "v1.12.1";
          name = "longhorn";
          targetNamespace = "longhorn-system";
          createNamespace = true;
          hash = "sha256-yM9LNanYcs1ffkT9JtjmrHwquu5C9OLyoLDrvG46YRY=";
          values = {
            defaultSettings = {
              createDefaultDiskLabeledNodes = true;
            };
            longhornDriver = {
              nodeSelector = {
                "longhorn.io/only" = "true";
              };
            };
            longhornManager = {
              nodeSelector = {
                "longhorn.io/only" = "true";
              };
            };
          };
        };
      };

    }
    // lib.optionalAttrs (serverAddr != null) { inherit serverAddr; };

  systemd.services.k3s = lib.mkMerge [
    (lib.mkIf config.services.tailscale.enable {
      # Wait for Tailscale at boot, but do not restart embedded etcd when
      # tailscaled is manually restarted or briefly reconnects.
      after = [ "tailscaled.service" ];
      wants = [ "tailscaled.service" ];
    })
    {
      serviceConfig.ExecStartPre = [
        (pkgs.writeShellScript "k3s-wait-for-tailscale" ''
          for attempt in $(${pkgs.coreutils}/bin/seq 1 60); do
            if ${pkgs.iproute2}/bin/ip -4 addr show dev tailscale0 scope global | ${pkgs.gnugrep}/bin/grep -q 'inet '; then
              exit 0
            fi
            ${pkgs.coreutils}/bin/sleep 1
          done
          echo "tailscale0 has no global IPv4 address after 60 seconds" >&2
          exit 1
        '')
      ];
    }
  ];

  systemd.tmpfiles.rules = [
    "L+ /usr/local/bin/iscsiadm - - - - /run/current-system/sw/bin/iscsiadm"
  ];

  environment.etc = {
    "rancher/k3s/registries.yaml" = {
      text = ''
        mirrors:
          docker.io:
            endpoint:
              - "http://nixos-rpi5:5000"
              - "https://registry-1.docker.io"
          rancher:
            endpoint:
              - "http://nixos-rpi5:5000"
              - "https://rancher.mirror.aliyuncs.com"
      '';
    };
  };
}
