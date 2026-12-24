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
  strataPython = pkgs.python3.withPackages (
    ps: with ps; [
      jinja2
      numpy
      pillow
      psutil
      pyyaml
      regex
      requests
      textual
      tqdm
      truststore
      zstandard
    ]
  );
  setup = "${cfg.package}/${pkgs.python3.sitePackages}/setup.py";
  profile = "${settings.installDir}/strata-${settings.family}-${lib.toLower settings.model}.json";
  imageRuntimeDir = "${settings.installDir}/runtime/${builtins.baseNameOf (toString cfg.package)}";
  rocmImageSdk = pkgs.symlinkJoin {
    name = "strata-rocm-image-sdk";
    paths = with pkgs.rocmPackages; [
      clr
      hipblas
      hipblas-common
      hipblaslt
      hipcc
      llvm.rocm-toolchain
      rocblas
      rocm-comgr
      rocm-core
      rocm-device-libs
      rocm-runtime
    ];
    ignoreCollisions = true;
  };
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

          imageBackend = lib.mkOption {
            type = lib.types.enum [
              "cuda"
              "hip"
              "vulkan"
              "cpu"
            ];
            default = "hip";
            description = "Backend for Strata's optional image-generation engine.";
          };

          imageArch = lib.mkOption {
            type = lib.types.str;
            default = "gfx1101";
            description = "GPU architecture used to compile Strata's HIP image engine.";
          };

          imageQuant = lib.mkOption {
            type = lib.types.enum [
              "Q4_K_M"
              "Q6_K"
              "Q8_0"
            ];
            default = "Q6_K";
            description = "Quantization for Qwen-Image-2.1-Turbo.";
          };

          imageGpuPolicy = lib.mkOption {
            type = lib.types.enum [
              "auto"
              "keep"
              "shrink"
              "unload"
            ];
            default = "unload";
            description = "How Strata frees GPU memory for image-generation jobs.";
          };

          imageMaxSide = lib.mkOption {
            type = lib.types.ints.positive;
            default = 1024;
            description = "Maximum width or height for generated images.";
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
      path = [
        pkgs.bash
        pkgs.cmake
        pkgs.ninja
        pkgs.stdenv.cc
        rocmImageSdk
      ];
      environment = {
        HOME = home;
        ROCM_PATH = toString rocmImageSdk;
        STRATA_ALLOWED_HOSTS = "nixos-minidesk.ts.wenjin.me";
        XDG_DATA_HOME = xdgDataHome;
      };
      preStart = ''
        set -eu
        PYTHONNOUSERSITE=1 STRATA_CONTROL_INSTALL=1 STRATA_INSTALL_DIR=${lib.escapeShellArg settings.installDir} \
          ${strataPython}/bin/python3 ${lib.escapeShellArg setup} --setup --yes --no-start \
          --family ${settings.family} --model ${settings.model} --context ${toString settings.context} \
          --vision ${settings.vision} --mtp ${settings.mtp} --parallel ${toString settings.parallel} \
          --backend ${settings.backend} --data-dir ${settings.dataDir}
        if [ ! -f ${lib.escapeShellArg "${imageRuntimeDir}/.nix-source"} ]; then
          rm -rf ${lib.escapeShellArg imageRuntimeDir}
          mkdir -p ${lib.escapeShellArg imageRuntimeDir}
          cp -r --no-preserve=mode,ownership ${lib.escapeShellArg "${cfg.package}/${pkgs.python3.sitePackages}/."} ${lib.escapeShellArg imageRuntimeDir}
          printf '%s\n' ${lib.escapeShellArg (toString cfg.package)} > ${lib.escapeShellArg "${imageRuntimeDir}/.nix-source"}
        fi
        PYTHONNOUSERSITE=1 ${strataPython}/bin/python3 \
          ${lib.escapeShellArg "${imageRuntimeDir}/tools/image/install.py"} \
          --config ${lib.escapeShellArg profile} --backend ${settings.imageBackend} --arch ${settings.imageArch} \
          --quant ${settings.imageQuant} --gpu-policy ${settings.imageGpuPolicy} \
          --models-dir ${lib.escapeShellArg "${settings.dataDir}/models"} --yes
        # Keep the API available while deferring model and vision engine loading until inference.
        ${pkgs.jq}/bin/jq --argjson seconds ${toString settings.idleUnloadSeconds} --argjson maxSide ${toString settings.imageMaxSide} \
          '.idle_unload_s = $seconds | .lazy_load = true | .images.max_side = $maxSide | .images.max_n = 1' \
          ${lib.escapeShellArg profile} > ${lib.escapeShellArg "${profile}.tmp"}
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
