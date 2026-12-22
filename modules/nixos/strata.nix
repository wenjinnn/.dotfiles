{
  config,
  lib,
  me,
  pkgs,
  ...
}:
let
  cfg = config.services.strata;
  settings = cfg.settings;
  home = config.users.users.${cfg.user}.home;
  xdgDataHome = "${home}/.local/share";
  strata = lib.getExe cfg.package;
  profile = "${settings.installDir}/strata-${settings.family}-${lib.toLower settings.model}.json";
in
{
  options.services.strata = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to configure the Strata local model server.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.strata-cli;
      description = "Strata CLI package used to prepare and serve the model.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = me.username;
      description = "Unprivileged user that owns Strata's model and runtime files.";
    };

    settings = lib.mkOption {
      default = { };
      description = "Strata model, serving, and runtime-data settings.";
      type = lib.types.submodule {
        options = {
          family = lib.mkOption {
            type = lib.types.str;
            default = "qwen4-35b-a3b";
            description = "Strata model family.";
          };

          model = lib.mkOption {
            type = lib.types.str;
            default = "GSQ-RCO-IQ2_S-abliterated";
            description = "Model choice within the selected family.";
          };

          backend = lib.mkOption {
            type = lib.types.enum [
              "cuda"
              "hip"
              "sycl"
            ];
            default = "hip";
            description = "Strata engine backend.";
          };

          context = lib.mkOption {
            type = lib.types.ints.positive;
            default = 262144;
            description = "Maximum context length in tokens.";
          };

          parallel = lib.mkOption {
            type = lib.types.ints.positive;
            default = 1;
            description = "Number of concurrent requests.";
          };

          vision = lib.mkOption {
            type = lib.types.enum [
              "yes"
              "no"
              "gpu"
              "cpu"
            ];
            default = "cpu";
            description = "Vision mode passed to Strata's installer.";
          };

          mtp = lib.mkOption {
            type = lib.types.enum [
              "on"
              "off"
              "auto"
            ];
            default = "off";
            description = "Multi-token prediction mode.";
          };

          idleUnloadSeconds = lib.mkOption {
            type = lib.types.ints.unsigned;
            default = 300;
            description = "Unload the model after this many idle seconds; zero disables unloading.";
          };

          host = lib.mkOption {
            type = lib.types.str;
            default = "0.0.0.0";
            description = "Bind address; the NixOS firewall allows the API only through tailscale0.";
          };

          port = lib.mkOption {
            type = lib.types.port;
            default = 8080;
            description = "Local model API port.";
          };

          dataDir = lib.mkOption {
            type = lib.types.str;
            default = "${xdgDataHome}/strata/Strata-data";
            description = "Writable directory for downloaded model and prepared files.";
          };

          installDir = lib.mkOption {
            type = lib.types.str;
            default = "${xdgDataHome}/strata/install";
            description = "Writable directory for Strata's generated engine configuration.";
          };
        };
      };
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ settings.port ];

    systemd.services.strata = {
      description = "Strata local model server";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      environment = {
        HOME = home;
        XDG_DATA_HOME = xdgDataHome;
      };
      preStart = ''
        set -eu
        ${strata} install -- --yes --no-start --family ${settings.family} --model ${settings.model} --context ${toString settings.context} --vision ${settings.vision} --mtp ${settings.mtp} --parallel ${toString settings.parallel} --backend ${settings.backend} --data-dir ${settings.dataDir}
        ${pkgs.jq}/bin/jq --argjson seconds ${toString settings.idleUnloadSeconds} '.idle_unload_s = $seconds' ${lib.escapeShellArg profile} > ${lib.escapeShellArg "${profile}.tmp"}
        mv ${lib.escapeShellArg "${profile}.tmp"} ${lib.escapeShellArg profile}
      '';
      serviceConfig = {
        User = cfg.user;
        WorkingDirectory = home;
        ExecStart = "${strata} serve --profile ${profile} --host ${settings.host} --port ${toString settings.port} --quiet";
        Restart = "on-failure";
        RestartSec = "5s";
        TimeoutStartSec = "infinity";
        TimeoutStopSec = "45s";
      };
    };
  };
}
