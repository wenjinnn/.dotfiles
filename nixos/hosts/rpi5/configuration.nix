# This is your system's configuration file.
# Use this to configure your system environment (it replaces /etc/nixos/configuration.nix)
{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  me,
  ...
}:
let
  syncthingBaseSettings = builtins.fromJSON (
    builtins.readFile ../../../home-manager/syncthing-settings.json
  );
  syncthingSettings = syncthingBaseSettings // {
    devices = lib.removeAttrs syncthingBaseSettings.devices [ "rpi5" ];
    folders = lib.mapAttrs (
      _: folder:
      folder
      // {
        devices = lib.filter (device: device != "rpi5") folder.devices;
      }
    ) syncthingBaseSettings.folders;
  };
  syncthingFolderAcl = pkgs.writeShellScript "syncthing-folder-acl" ''
    set -euo pipefail
    ${lib.concatMapStringsSep "\n" (
      path: "${pkgs.acl}/bin/setfacl -R -m u:syncthing:rwX -- ${lib.escapeShellArg path}"
    ) (builtins.attrNames syncthingBaseSettings.folders)}
  '';
in
{
  # You can import other NixOS modules here
  imports = with outputs.nixosModules; [
    # If you want to use modules your own flake exports (from modules/nixos):

    # Or modules from other flakes (such as nixos-hardware):
    # inputs.hardware.nixosModules.common-cpu-amd
    # inputs.hardware.nixosModules.common-ssd

    # You can also split up your configuration and import pieces of it here:
    # ./users.nix
    (k3s {
      serverAddr = "https://nixos:6443";
      moreExtraFlags = [
        "--node-label=traefik=primary"
        "--node-label=longhorn.io/only=true"
      ];
    })
    mihomo
    sops
    firewall
    tailscale
    cachix
    podman
    reef-roll-filter-ble-gateway
    ../../users.nix
    ./disko-usb-btrfs.nix
    ./pi5-configtxt.nix

    # Import your generated (nixos-generate-config) hardware configuration
    #./hardware-configuration.nix
  ];

  nixpkgs = {
    buildPlatform = "x86_64-linux";
    hostPlatform = lib.mkForce {
      system = "aarch64-linux";
      # GHC's external interpreter executes target AArch64 binaries through
      # QEMU during cross compilation. Use the feature-complete model so
      # GHC's external interpreter can execute all generated AArch64 code.
      emulator = pkgs: "${pkgs.buildPackages.writeShellScript "qemu-aarch64-max" ''
        exec ${pkgs.buildPackages.qemu-user}/bin/qemu-aarch64 -cpu max "$@"
      ''}";
    };
    # You can add overlays here
    overlays = lib.mkAfter [
      outputs.overlays.additions
      outputs.overlays.modifications
      (final: prev: {
        kubernetes = prev.kubernetes.overrideAttrs (old: {
          # Kubernetes does not infer the Nix cross-compilation platform.
          env.KUBE_BUILD_PLATFORMS =
            "${final.stdenv.hostPlatform.go.GOOS}/${final.stdenv.hostPlatform.go.GOARCH}";
          # Prevent gimme from downloading a host Go toolchain.
          env.GOTOOLCHAIN = "local";
          # Kubernetes guesses aarch64-linux-gnu-gcc, but Nix uses the full
          # target triple for the cross compiler. Strip Go's host-only -m64
          # flag before invoking the target compiler.
          env.KUBE_LINUX_ARM64_CC = "${final.buildPackages.writeShellScript "kube-aarch64-gcc" ''
            args=()
            for arg in "$@"; do
              case "$arg" in
                -m64|-m32) ;;
                *) args+=("$arg") ;;
              esac
            done
            unset NIX_CFLAGS_COMPILE NIX_CFLAGS_LINK NIX_LDFLAGS
            exec ${final.stdenv.cc}/bin/${final.stdenv.cc.targetPrefix}gcc "''${args[@]}"
          ''}";
          env.NIX_CFLAGS_COMPILE = "";
          env.NIX_CFLAGS_LINK = "";
          buildPhase = ''
            runHook preBuild
            substituteInPlace "hack/update-generated-docs.sh" \
              --replace "make" "make SHELL=${final.runtimeShell}"
            patchShebangs ./hack ./cluster/addons
            make cross \
              "SHELL=${final.runtimeShell}" \
              "WHAT=$WHAT" \
              "KUBE_BUILD_PLATFORMS=${final.stdenv.hostPlatform.go.GOOS}/${final.stdenv.hostPlatform.go.GOARCH}"
            ./hack/update-generated-docs.sh
            runHook postBuild
          '';
          postPatch = (old.postPatch or "") + ''
            patchShebangs third_party/gimme/gimme
          '';
        });
        kubectl = prev.kubectl.overrideAttrs (old: {
          # kubectl only needs the two client binaries. `make cross` also
          # builds Kubernetes servers/tests and pulls in runtime/cgo, where
          # upstream injects host-only -m64 flags into the ARM compiler.
          buildPhase = ''
            runHook preBuild
            substituteInPlace "hack/update-generated-docs.sh" \
              --replace "make" "make SHELL=${final.runtimeShell}"
            patchShebangs ./hack ./cluster/addons
            make all \
              "SHELL=${final.runtimeShell}" \
              "WHAT=cmd/kubectl cmd/kubectl-convert" \
              "KUBE_BUILD_PLATFORMS=${final.stdenv.hostPlatform.go.GOOS}/${final.stdenv.hostPlatform.go.GOARCH}"
            ./hack/update-generated-docs.sh
            runHook postBuild
          '';
        });
        crudini = prev.crudini.overridePythonAttrs (old: {
          # The default Python wrapper leaks the x86_64 build Python into the
          # AArch64 output, which is rejected by Nix's reference scanner.
          dontWrapPythonPrograms = true;
          postPatch = ''
            patchShebangs crudini-help tests/test.sh
            sed -i '1c#!${final.python3Packages.python.interpreter}' crudini.py
          '';
          postInstall = (old.postInstall or "") + ''
            sed -i '1c#!${final.python3Packages.python.interpreter}' $out/bin/crudini
          '';
        });
        libkrunfw = prev.libkrunfw.overrideAttrs (old: {
          # libkrunfw builds Linux host utilities while cross compiling its
          # AArch64 guest payload, so it needs the build-platform compiler and
          # the native libelf used by tools/objtool.
          nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
            final.buildPackages.stdenv.cc
            final.buildPackages.elfutils.dev
            final.buildPackages.elfutils.out
          ];
          # The upstream ARM tuning flag is also inherited by HOSTCC and
          # makes the x86_64 compiler reject -march=armv8-a+crypto.
          env.NIX_CFLAGS_COMPILE = "";
        });

        gdb = prev.gdb.overrideAttrs (old: {
          # The cross build disables GDB Python support, but its build still
          # invokes python3 for generated files.
          nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
            final.buildPackages.python3
          ];
        });
        atuin = prev.atuin.overrideAttrs (old: {
          # sqlx-macros is a host-side proc-macro. Its build scripts otherwise
          # leak target AArch64 SQLite/OpenSSL paths into the x86_64 linker.
          env.CARGO_TARGET_X86_64_UNKNOWN_LINUX_GNU_RUSTFLAGS =
            "-L native:${final.buildPackages.sqlite.out}/lib -L native:${final.buildPackages.openssl.out}/lib";
        });
        pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
          (_pythonFinal: pythonPrev: {
            gattlib = pythonPrev.gattlib.overridePythonAttrs (old: {
              # Its PEP 517 backend invokes pkg-config during metadata
              # generation; use the build-platform executable.
              nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
                final.buildPackages.buildPackages.pkg-config
              ];
            });
          })
        ];
        haskellPackages = prev.haskellPackages.extend (_haskellFinal: haskellPrev: {
          hercules-ci-cnix-store = haskellPrev.hercules-ci-cnix-store.overrideAttrs (old: {
            # The package invokes unprefixed pkg-config from a cross build.
            nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
              final.buildPackages.buildPackages.pkg-config
            ];
            # nix-util.pc refers to target crypto libraries which are not
            # propagated through nix's cross splice.
            buildInputs = (old.buildInputs or [ ]) ++ [
              final.libblake3
              final.libsodium
            ];
          });
        });
        talloc = prev.talloc.overrideAttrs (old: {
          # Waf inherits the user's colour setting as the invalid value
          # "pu" in this cross build; force its supported non-colour mode.
          env.WAF_COLOR = "no";
          wafConfigureFlags = (old.wafConfigureFlags or [ ]) ++ [ "--color=no" ];
        });
        tdb = prev.tdb.overrideAttrs (old: {
          env.WAF_COLOR = "no";
          wafConfigureFlags = (old.wafConfigureFlags or [ ]) ++ [ "--color=no" ];
        });
        tevent = prev.tevent.overrideAttrs (old: {
          env.WAF_COLOR = "no";
          wafConfigureFlags = (old.wafConfigureFlags or [ ]) ++ [ "--color=no" ];
        });
        crun = prev.crun.overrideAttrs (old: {
          # crun's configure/tests invoke unprefixed host tools while the
          # ordinary cross splice provides target-prefixed wrappers.
          nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
            final.buildPackages.buildPackages.pkg-config
            final.buildPackages.buildPackages.python3
          ];
        });
        php84 = prev.php84.unwrapped.buildEnv {
          extensions = ({ all, ... }: with all; [
            bcmath
            calendar
            curl
            ctype
            dom
            exif
            fileinfo
            filter
            ftp
            gd
            gettext
            gmp
            iconv
            intl
            ldap
            mbstring
            mysqli
            mysqlnd
            openssl
            pcntl
            pdo
            pdo_mysql
            pdo_odbc
            pdo_pgsql
            pgsql
            posix
            readline
            session
            simplexml
            sockets
            soap
            sodium
            sysvsem
            sqlite3
            tokenizer
            xmlreader
            xmlwriter
            zip
            zlib
            (opcache.overrideAttrs (old: {
              nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
                final.buildPackages.stdenv.cc
              ];
              configureFlags = (old.configureFlags or [ ]) ++ [
                "BUILD_CC=${final.buildPackages.stdenv.cc}/bin/cc"
                "--disable-opcache-jit"
              ];
              env.CC_FOR_BUILD = "${final.buildPackages.stdenv.cc}/bin/cc";
              env.BUILD_CC = "${final.buildPackages.stdenv.cc}/bin/cc";
              env.PHP_BUILD_CC = "${final.buildPackages.stdenv.cc}/bin/cc";
              postConfigure = (old.postConfigure or "") + ''
                if [ -f Makefile ]; then
                  sed -i -E \
                    's|^((CC|BUILD_CC)[[:space:]]*=[[:space:]]*)none$|\1${final.buildPackages.stdenv.cc}/bin/cc|' \
                    Makefile
                fi
              '';
            }))
          ]);
        };
        phpExtensions = prev.phpExtensions // {
          smbclient = prev.phpExtensions.smbclient.overrideAttrs (old: {
            nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
              final.buildPackages.buildPackages.pkg-config
            ];
          });
        };
        php84Extensions = prev.php84Extensions // {
          opcache = prev.php84Extensions.opcache.overrideAttrs (old: {
            # The JIT generator builds minilua for the build machine, but PHP's
            # cross configure leaves that compiler as the literal command
            # "none". Supply the native compiler and repair generated Makefile
            # assignments before the extension build starts.
            nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
              final.buildPackages.stdenv.cc
            ];
            configureFlags = (old.configureFlags or [ ]) ++ [
              "BUILD_CC=${final.buildPackages.stdenv.cc}/bin/cc"
              # JIT's minilua is a native build helper; PHP's cross configure
              # otherwise hardcodes BUILD_CC=none. Opcache itself remains on.
              "--disable-opcache-jit"
            ];
            env.CC_FOR_BUILD = "${final.buildPackages.stdenv.cc}/bin/cc";
            env.BUILD_CC = "${final.buildPackages.stdenv.cc}/bin/cc";
            env.PHP_BUILD_CC = "${final.buildPackages.stdenv.cc}/bin/cc";
            postConfigure = (old.postConfigure or "") + ''
              if [ -f Makefile ]; then
                sed -i -E \
                  's|^((CC|BUILD_CC)[[:space:]]*=[[:space:]]*)none$|\1${final.buildPackages.stdenv.cc}/bin/cc|' \
                  Makefile
              fi
            '';
          });
          smbclient = prev.php84Extensions.smbclient.overrideAttrs (old: {
            nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
              final.buildPackages.buildPackages.pkg-config
            ];
          });
        };
        qbittorrent = prev.qbittorrent.overrideAttrs (old: {
          # Qt's LinguistTools CMake package is in the dev output of qttools;
          # the default dependency only exposes its runtime output in this
          # cross build.
          buildInputs = (old.buildInputs or [ ]) ++ [
            final.qt6.qttools.outPath
            final.qt6.qttools.dev.outPath
          ];
        });
        home-assistant = prev.home-assistant.override {
          packageOverrides = _pythonFinal: pythonPrev: {
            # ruff is a test-only dependency but is incorrectly checked as a
            # runtime dependency by this cross-built wheel.
            hassfest = pythonPrev.hassfest.overridePythonAttrs (_: {
              dontCheckRuntimeDeps = true;
            });
          };
        };
      })
      # (final: prev: {
      #   nix = prev.nix.overrideAttrs (_: {
      #     # Nix 2.35 builds its functional suite as an internal check input,
      #     # not as a top-level nixpkgs attribute. Disable the parent package's
      #     # check phase on the target RPi5 to avoid building that suite.
      #     doCheck = false;
      #   });
      #   fish = prev.fish.overrideAttrs (_: {
      #     # These checks are unreliable under the RPi5/aarch64 build environment.
      #     doCheck = false;
      #   });
      #   mdbook = prev.mdbook.overrideAttrs (_: {
      #     # The missing-renderer suite is incompatible with this build environment.
      #     doCheck = false;
      #   });
      #   pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
      #     (_pythonFinal: pythonPrev: {
      #       # These suites are timing-sensitive or unreliable under the
      #       # RPi5/aarch64 build environment; runtime code is unchanged.
      #       chardet = pythonPrev.chardet.overridePythonAttrs (_: {
      #         doCheck = false;
      #       });
      #       dunamai = pythonPrev.dunamai.overridePythonAttrs (_: {
      #         doCheck = false;
      #       });
      #       hypothesis = pythonPrev.hypothesis.overridePythonAttrs (_: {
      #         doCheck = false;
      #       });
      #       mypy = pythonPrev.mypy.overridePythonAttrs (_: {
      #         doCheck = false;
      #       });
      #       numpy = pythonPrev.numpy.overridePythonAttrs (_: {
      #         doCheck = false;
      #       });
      #     })
      #   ];
      # })
      # (final: prev: {
      #   mdbook = prev.mdbook.overrideAttrs (_: {
      #     # The missing-renderer suite is incompatible with this build environment.
      #     doCheck = false;
      #   });
      #   pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
      #     (_pythonFinal: pythonPrev: {
      #       # These suites are too timing-sensitive or unreliable under the
      #       # RPi5/aarch64 build environment; runtime code is unchanged.
      #       chardet = pythonPrev.chardet.overridePythonAttrs (_: {
      #         doCheck = false;
      #       });
      #       dunamai = pythonPrev.dunamai.overridePythonAttrs (_: {
      #         doCheck = false;
      #       });
      #       mypy = pythonPrev.mypy.overridePythonAttrs (_: {
      #         doCheck = false;
      #       });
      #       numpy = pythonPrev.numpy.overridePythonAttrs (_: {
      #         doCheck = false;
      #       });
      #     })
      #   ];
      # })
      # Redis 8.8 has timing-sensitive tests that fail on aarch64.
      # (final: prev: {
      # redis = prev.redis.overrideAttrs (_: {
      #   doCheck = false;
      # });
      # wxwidgets_3_2 = prev.wxwidgets_3_2.override {
      #   withWebKit = false;
      # };
      # libsecret = prev.libsecret.override {
      #   withIntrospection = false;
      # };
      # # The X11/Xvfb check exits 99 on the RPi builder.
      # libxkbcommon = prev.libxkbcommon.overrideAttrs (_: {
      #   doCheck = false;
      # });
      # pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
      #   (_pythonFinal: pythonPrev: {
      # cryptography = pythonPrev.cryptography.overridePythonAttrs (_: {
      #   doCheck = false;
      # });
      # # ponytail: websockets' sync test is flaky on the low-power RPi builder; runtime is unchanged.
      # websockets = pythonPrev.websockets.overridePythonAttrs (_: {
      #   doCheck = false;
      # });
      # # Multiprocess launch tests repeatedly crash xdist workers on the RPi5 builder.
      # debugpy = pythonPrev.debugpy.overrideAttrs (_: {
      #   doInstallCheck = false;
      # });
      # # Cache timing tests fail on the RPi5 after long test runs.
      # diskcache = pythonPrev.diskcache.overrideAttrs (_: {
      #   doInstallCheck = false;
      # });
      # # Moto's integration suite reaches AWS endpoints and has sub-second performance assertions.
      # moto = pythonPrev.moto.overrideAttrs (_: {
      #   doInstallCheck = false;
      # });
      # # Its snapshot and 5s timeout tests are unreliable on the RPi5 builder.
      # hass-nabucasa = pythonPrev.hass-nabucasa.overrideAttrs (_: {
      #   doInstallCheck = false;
      # });
      # # Skip the slow install suite and allow CMake's RPi5 probe more time.
      # scikit-build-core = pythonPrev.scikit-build-core.overrideAttrs (old: {
      #   doInstallCheck = false;
      #   # postPatch = (old.postPatch or "") + ''
      #   #   substituteInPlace src/scikit_build_core/program_search.py \
      #   #     --replace-fail "BASE_TIMEOUT = 5" "BASE_TIMEOUT = 60"
      #   # '';
      # });
      # # The test's fixed 10s process join is too short on the RPi5.
      # pyzmq = pythonPrev.pyzmq.overridePythonAttrs (old: {
      #   disabledTests = (old.disabledTests or [ ]) ++ [ "test_process_teardown" ];
      # });
      # chacha20poly1305-reuseable = pythonPrev.chacha20poly1305-reuseable.overridePythonAttrs (_: {
      #   doCheck = false;
      # });
      # zigpy = pythonPrev.zigpy.overridePythonAttrs (_: {
      #   doCheck = false;
      # });
      # # zeroconf's circular-import test exceeds pytest-timeout on the RPi builder.
      # zeroconf = pythonPrev.zeroconf.overridePythonAttrs (_: {
      #   doCheck = false;
      # });
      #   })
      # ];
      # })
    ];
    # Configure your nixpkgs instance
    config = {
      # Disable if you don't want unfree packages
      allowUnfree = true;
    };
  };

  # The Raspberry Pi module supplies its kernel package from the
  # nixos-raspberrypi flake, so customize that package set explicitly rather
  # than trying to replace nixpkgs' unrelated linuxPackages_rpi5 attribute.
  boot.kernelPackages =
    let
      rpiKernelPackages = inputs.nixos-raspberrypi.packages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_rpi5;
    in
    lib.mkForce (
      rpiKernelPackages.extend (_self: super: {
        kernel = super.kernel.overrideAttrs (old: {
          # resolve_btfids is a host-side kernel tool; disable BTF generation
          # because this cross build otherwise feeds target ARM flags to it.
          postConfigure = (old.postConfigure or "") + ''
            for option in DEBUG_INFO_BTF DEBUG_INFO_BTF_MODULES; do
              sed -i -E \
                "s|^CONFIG_$option=.*$|# CONFIG_$option is not set|" \
                "$buildRoot/.config"
              if ! grep -q "^# CONFIG_$option is not set$" "$buildRoot/.config"; then
                printf '# CONFIG_%s is not set\n' "$option" >> "$buildRoot/.config"
              fi
            done
            make -C "$buildRoot" olddefconfig
          '';
        });
      })
    );

  time.timeZone = "Asia/Shanghai";

  # Headscale advertises the Tailscale service names, but the host itself
  # cannot resolve its own ts.wenjin.me name during early boot.
  networking.hosts."100.64.0.1" = [ "nextcloud.ts.${me.domain}" ];
  networking.hosts."100.64.0.4" = [ "nixos" ];

  environment.systemPackages = with pkgs; [
    home-manager
    tmux
    gnumake
    git
  ];
  zramSwap = {
    enable = true;
    memoryPercent = 75;
    algorithm = "zstd";
  };

  sops.secrets.RPI5_AMULE_EC_PASSWORD = { };
  sops.secrets.RPI5_PASS = { };
  sops.templates."iwd-ap" = {
    restartUnits = [ "iwd-ap.service" ];
    content = ''
      [General]
      # Keep the AP on 5 GHz channel 36 with 20 MHz width; this leaves
      # the 2.4 GHz radio time available for BLE on the RPi5.
      Channel=36
      DisableHT=true

      [Security]
      Passphrase=${config.sops.placeholder.RPI5_PASS}
    '';
  };

  services = {
    reef-roll-filter-ble-gateway = {
      enable = true;
      mode = "auto";
      modeCheckInterval = 3600;
      scheduledCheckTime = "19:32";
    };
    watchdogd = {
      enable = true;
      settings = {
        timeout = 15;
        interval = 5;
        safe-exit = true;

        # Built-in: memory usage monitoring
        meminfo = {
          enabled = true;
          interval = 10;
          warning = 0.90; # 90% used -> log warning
          critical = 0.98; # 95% used -> reboot
          logmark = true;
        };

        # Built-in: system load monitoring
        loadavg = {
          enabled = true;
          interval = 15;
          warning = 6; # 1.5x of 4 cores
          critical = 12; # 3x of 4 cores -> reboot
          logmark = true;
        };

      };
    };
    nginx = {
      enable = true;
      recommendedOptimisation = true;
      recommendedProxySettings = true;
      recommendedTlsSettings = true;
      virtualHosts = {
        "syncthing.ts.${me.domain}" = {
          locations."/" = {
            proxyPass = "http://127.0.0.1:8384";
            proxyWebsockets = true;
          };
        };
        "qbittorrent.ts.${me.domain}" = {
          locations."/" = {
            proxyPass = "http://127.0.0.1:8080";
            proxyWebsockets = true;
          };
        };
        "matrix.ts.${me.domain}" = {
          locations."/" = {
            proxyPass = "http://127.0.0.1:6167";
            proxyWebsockets = true;
          };
          locations."/_matrix/federation" = {
            proxyPass = "http://127.0.0.1:6167";
          };
        };
        "homeassistant.ts.${me.domain}" = {
          locations."/" = {
            proxyPass = "http://127.0.0.1:8123";
            proxyWebsockets = true;
          };
        };
        "amule.ts.${me.domain}" = {
          locations."/" = {
            proxyPass = "http://127.0.0.1:4711";
            proxyWebsockets = true;
          };
        };
        "ariang.ts.${me.domain}" = {
          locations."/" = {
            root = "${pkgs.ariang}/share/ariang";
            index = "index.html";
          };
          locations."/jsonrpc" = {
            proxyPass = "http://127.0.0.1:6800/jsonrpc";
            proxyWebsockets = true;
          };
        };
        "atuin.ts.${me.domain}" = {
          locations."/" = {
            proxyPass = "http://127.0.0.1:8888";
          };
        };
      };
    };
    nextcloud = {
      enable = true;
      hostName = "nextcloud.ts.${me.domain}";
      database.createLocally = true;
      configureRedis = false;
      phpExtraExtensions = all: [ all.smbclient ];
      # autoUpdateApps.enable = true;
      # extraApps = {
      #   inherit (config.services.nextcloud.package.packages.apps)
      #     contacts
      #     calendar
      #     tasks
      #     ;
      # };
      # extraAppsEnable = true;
      appstoreEnable = true;
      config = {
        dbtype = "pgsql";
      };
      settings = {
        overwriteprotocol = "http";
      };
    };
    matrix-conduit = {
      enable = true;
      settings.global = {
        server_name = "ts.${me.domain}";
        address = "127.0.0.1";
        port = 6167;
        allow_registration = false;
        max_request_size = 52428800;
      };
    };
    postgresql.enable = true;
    home-assistant = {
      enable = true;
      customComponents = with pkgs.home-assistant-custom-components; [
        xiaomi_home
        xiaomi_gateway3
        xiaomi_miot
      ];
      extraPackages =
        python3Packages: with python3Packages; [
          gtts
        ];
      config = {
        http = {
          use_x_forwarded_for = true;
          trusted_proxies = [
            "127.0.0.1"
          ];
        };
        homeassistant = {
          name = "Home";
        };
      };
    };
    atuin = {
      enable = true;
      openFirewall = true;
      openRegistration = true;
      maxHistoryLength = 100000;
    };
    tailscale = {
      authKeyFile = config.sops.secrets.RPI5_TAILSCALE_AUTHKEY.path;
      useRoutingFeatures = "both";
      extraUpFlags = [ "--advertise-exit-node" ];
      # dnsmasq/openresolv owns /etc/resolv.conf on this host.
      extraSetFlags = [ "--accept-dns=false" ];
    };
    syncthing = {
      enable = true;
      openDefaultPorts = true;
      guiAddress = "http://0.0.0.0:8384";
      settings = syncthingSettings;
      # Preserve any existing Pi-only peers/folders while adding the shared set.
      overrideDevices = false;
      overrideFolders = false;
    };
    amule = {
      user = me.username;
      enable = true;
      dataDir = "/home/wenjin/amule";
      ExternalConnectPasswordFile = config.sops.secrets.RPI5_AMULE_EC_PASSWORD.path;
      WebServerPasswordFile = config.sops.secrets.RPI5_AMULE_EC_PASSWORD.path;
      openExternalConnectPort = true;
      openWebServerPort = true;
      settings = {
        ExternalConnect.AcceptExternalConnections = 1;
        AmuleApi.Enabled = 1;
        eMule.IncomingDir = "/home/wenjin/Videos/amule";
        eMule.TempDir = "/home/wenjin/Videos/amule/Temp";
      };
    };
    aria2 = {
      enable = true;
      openPorts = true;
      serviceUMask = "0000";
      rpcSecretFile = config.sops.secrets.RPI5_ARIA2_SECRET.path;
      downloadDirPermission = "0775";
      settings = {
        input-file = "/home/wenjin/Videos/aria2/aria2.session";
        save-session = "/home/wenjin/Videos/aria2/aria2.session";
        bt-tracker = "udp://tracker.opentrackr.org:1337/announce,http://tracker.opentrackr.org:1337/announce,udp://open.demonii.com:1337/announce,udp://open.stealth.si:80/announce,udp://exodus.desync.com:6969/announce,udp://wepzone.net:6969/announce,udp://tracker.wepzone.net:6969/announce,udp://tracker.torrent.eu.org:451/announce,udp://tracker.theoks.net:6969/announce,udp://tracker.srv00.com:6969/announce,udp://tracker.qu.ax:6969/announce,udp://tracker.filemail.com:6969/announce,udp://tracker.corpscorp.online:80/announce,udp://tracker.bittor.pw:1337/announce,udp://tracker.alaskantf.com:6969/announce,udp://tracker-udp.gbitt.info:80/announce,udp://t.overflow.biz:6969/announce,udp://opentracker.io:6969/announce,udp://open.dstud.io:6969/announce,udp://explodie.org:6969/announce,udp://bittorrent-tracker.e-n-c-r-y-p-t.net:1337/announce,https://tracker.zhuqiy.com:443/announce,https://tracker.pmman.tech:443/announce,https://tracker.moeblog.cn:443/announce,https://tracker.bt4g.com:443/announce,https://torrent.tracker.durukanbal.com:443/announce,https://cny.fan:443/announce,http://www.torrentsnipe.info:2701/announce,http://wepzone.net:6969/announce,http://tracker.zhuqiy.com:80/announce,http://tracker.wepzone.net:6969/announce,http://tracker.tritan.gg:8080/announce,http://tracker.sbsub.com:2710/announce,http://tracker.renfei.net:8080/announce,http://tracker.qu.ax:6969/announce,http://tracker.mywaifu.best:6969/announce,http://tracker.lintk.me:2710/announce,http://tracker.ipv6tracker.org:80/announce,http://tracker.dmcomic.org:2710/announce,http://tracker.dler.org:6969/announce,http://tracker.dler.com:6969/announce,http://tracker.dhitechnical.com:6969/announce,http://tracker.corpscorp.online:80/announce,http://tracker.bz:80/announce,http://tracker.bt4g.com:2095/announce,http://tracker.bt-hash.com:80/announce,http://tracker.bittor.pw:1337/announce,http://tracker.alaskantf.com:6969/announce,http://tr.kxmp.cf:80/announce,http://t.overflow.biz:6969/announce,http://servandroidkino.ru:80/announce,http://retracker.spark-rostov.ru:80/announce,http://open.trackerlist.xyz:80/announce,http://open.acgtracker.com:1096/announce,http://extracker.dahrkael.net:6969/announce,http://bvarf.tracker.sh:2086/announce,http://bittorrent-tracker.e-n-c-r-y-p-t.net:1337/announce,http://0d.kebhana.mx:443/announce,udp://utracker.ghostchu-services.top:6969/announce,udp://udp.tracker.projectk.org:23333/announce,udp://tracker.zupix.online:6969/announce,udp://tracker.tvunderground.org.ru:3218/announce,udp://tracker.tryhackx.org:6969/announce,udp://tracker.torrust-demo.com:6969/announce,udp://tracker.therarbg.to:6969/announce,udp://tracker.t-1.org:6969/announce,udp://tracker.startwork.cv:1337/announce,udp://tracker.plx.im:6969/announce,udp://tracker.playground.ru:6969/announce,udp://tracker.opentorrent.top:6969/announce,udp://tracker.ixuexi.click:6969/announce,udp://tracker.gmi.gd:6969/announce,udp://tracker.fnix.net:6969/announce,udp://tracker.flatuslifir.is:6969/announce,udp://tracker.ducks.party:1984/announce,udp://tracker.dler.org:6969/announce,udp://tracker.ddunlimited.net:6969/announce,udp://tracker.cloudbase.store:1333/announce,udp://tracker.bluefrog.pw:2710/announce,udp://tracker.1h.is:1337/announce,udp://tr4ck3r.duckdns.org:6969/announce,udp://torrentclub.online:54123/announce,udp://retracker.lanta.me:2710/announce,udp://rekcart.duckdns.org:15480/announce,udp://ns575949.ip-51-222-82.net:6969/announce,udp://martin-gebhardt.eu:25/announce,udp://leet-tracker.moe:1337/announce,udp://ipv4announce.sktorrent.eu:6969/announce,udp://evan.im:6969/announce,udp://d40969.acod.regrucolo.ru:6969/announce,udp://bandito.byterunner.io:6969/announce,https://tracker.iochimari.moe:443/announce,https://tracker.ghostchu-services.top:443/announce,https://tracker.gcrenwp.top:443/announce,https://tr.nyacat.pw:443/announce,https://t.213891.xyz:443/announce,https://shahidrazi.online:443/announce,http://tracker2.dler.org:80/announce,http://tracker.waaa.moe:6969/announce,http://tracker.tvunderground.org.ru:3218/announce,http://tracker.ghostchu-services.top:80/announce,http://tr.nyacat.pw:80/announce,http://tr.highstar.shop:80/announce,http://shubt.net:2710/announce,http://lucke.fenesisu.moe:6969/announce,http://buny.uk:6969/announce,http://aboutbeautifulgallopinghorsesinthegreenpasture.online:80/announce,http://1337.abcvg.info:80/announce";
        dir = "/home/wenjin/Videos/aria2";
        enable-rpc = true;
        rpc-listen-all = true;
        rpc-allow-origin-all = true;
      };
    };
    qbittorrent = {
      enable = true;
      openFirewall = true;
      user = "wenjin";
      group = "users";
    };
    samba = {
      enable = true;
      winbindd.enable = false;
      openFirewall = true;
      nmbd.enable = false;
      settings = {
        global = {
          "invalid users" = [
            "root"
          ];
          # "passwd program" = "/run/wrappers/bin/passwd %u";
          security = "user";
        };
        Music = {
          browseable = "yes";
          comment = "Music samba share.";
          "read only" = "no";
          "write list" = "root, @sambashare, aria2, @aria2";
          path = "/home/wenjin/Music";
          "admin users" = "@sambashare";
        };
        Videos = {
          browseable = "yes";
          comment = "Videos samba share.";
          "read only" = "no";
          "write list" = "root, @sambashare, aria2, @aria2";
          path = "/home/wenjin/Videos";
          "admin users" = "@sambashare";
        };
      };
    };
  };
  users.users = {
    nextcloud = {
      extraGroups = [
        "aria2"
        "users"
        "amule"
        "samba"
        "sambashare"
      ];
    };
  };
  boot.kernel.sysctl = {
    "net.ipv4.ip_forward" = 1;
    "net.ipv6.conf.all.forwarding" = 1;
    # Fix "Too many open files" during nix builds on RPi5
    "fs.file-max" = 524288;
    "fs.nr_open" = 524288;
  };
  boot.kernelParams = [
    "cgroup_enable=memory"
    "cgroup_memory=1"
  ];

  nix =
    let
      flakeInputs = lib.filterAttrs (_: lib.isType "flake") inputs;
    in
    builtins.seq flakeInputs {
      settings = {
        # Enable flakes and new 'nix' command
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        # Opinionated: disable global registry
        # flake-registry = "";
        # Workaround for https://github.com/NixOS/nix/issues/9574
        nix-path = lib.mapAttrsToList (n: _: "${n}=flake:${n}") flakeInputs;
        # Deduplicate and optimize nix store
        auto-optimise-store = true;
        trusted-users = [ "${me.username}" ];
        # the system-level substituers & trusted-public-keys
        # given the users in this list the right to specify additional substituters via:
        #    1. `nixConfig.substituers` in `flake.nix`
        substituters = [
          "https://cache.nixos.org"
          "https://nixos-raspberrypi.cachix.org"
        ];
        trusted-public-keys = [
          "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
        ];
      };
      # do garbage collection weekly to keep disk usage low
      gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than 7d";
      };
    };
  # The RPi5 kernel caps fs.nr_open at 524288; Nix's default 1048576
  # makes nix-daemon fail before it can start (systemd status 205/LIMITS).
  systemd.services.nix-daemon.serviceConfig.LimitNOFILE = lib.mkForce 524288;
  systemd.services.k3s.serviceConfig.LimitNOFILE = lib.mkForce 524288;
  programs = {
    gnupg.agent = {
      enable = true;
      enableSSHSupport = true;
    };
    bash = {
      blesh.enable = true;
      vteIntegration = true;
    };
    nix-ld.enable = true;
  };

  users.users.root.initialHashedPassword = "";
  system.nixos.tags =
    let
      cfg = config.boot.loader.raspberry-pi;
    in
    [
      "raspberry-pi-${cfg.variant}"
      cfg.bootloader
      config.boot.kernelPackages.kernel.version
    ];

  boot.tmp.useTmpfs = true;
  services.openssh = {
    enable = true;
    settings.PermitRootLogin = "yes";
  };
  # This is mostly portions of safe network configuration defaults that
  # nixos-images and srvos provide

  # networking.useNetworkd = true;
  # mdns
  networking.nat.enable = true;
  networking.nat.enableIPv6 = true;
  networking.firewall = {
    allowedUDPPorts = [
      5353
      1053
      53
      67
    ];
    allowedTCPPorts = [
      80
      5353
      1053
      53
      67
    ];
    trustedInterfaces = [ "wlan0" ];

    # extraCommands = "
    #   nft insert rule filter nixos-fw iifname wlan0  udp dport 67 accept
    #   nft insert rule filter nixos-fw iifname wlan0  udp dport 53 accept
    #   nft insert rule filter nixos-fw iifname wlan0  tcp dport 53 accept
    # ";
  };
  # networking.firewall.extraInputRules = ''
  #   iifname { "end0", "wlan0" } meta l4proto { tcp, udp } th dport 53 accept comment "DNS"
  #   iifname { "end0", "wlan0" } meta nfproto ipv4 udp dport 67 accept comment "DHCP server"
  # '';
  #
  systemd.network.networks = {
    "99-ethernet-default-dhcp".networkConfig.MulticastDNS = "yes";
    "99-wireless-client-dhcp".networkConfig.MulticastDNS = "yes";
  };
  services.dnsmasq = {
    enable = true;
    settings = {
      interface = [
        "wlan0"
      ];
      dhcp-range = "192.168.222.2,192.168.222.254,24h";
      dhcp-option = [
        "option:router,192.168.222.1"
        "option:dns-server,192.168.222.1"
      ];
      no-resolv = true;
      cache-size = 1000;
      # Keep bootstrapping independent from mihomo: mihomo needs DNS to
      # download GeoSite.dat before its own DNS listener on :1053 is ready.
      server = [
        "223.5.5.5"
        "223.6.6.6"
        "/ts.${me.domain}/100.100.100.100"
      ];
    };
  };

  # This comment was lifted from `srvos`
  # Do not take down the network for too long when upgrading,
  # This also prevents failures of services that are restarted instead of stopped.
  # It will use `systemctl restart` rather than stopping it with `systemctl stop`
  # followed by a delayed `systemctl start`.
  systemd.services = {
    syncthing-folder-acl = {
      description = "Grant Syncthing access to the shared folder";
      before = [ "syncthing.service" ];
      requiredBy = [ "syncthing.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = syncthingFolderAcl;
      };
    };
    iwd-ap = {
      description = "Start the iwd access point";
      wantedBy = [ "multi-user.target" ];
      after = [
        "iwd.service"
        "sops-nix.service"
        "sys-subsystem-net-devices-wlan0.device"
      ];
      wants = [ "sys-subsystem-net-devices-wlan0.device" ];
      requires = [ "iwd.service" ];
      partOf = [ "iwd.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStartPre = "${pkgs.coreutils}/bin/install -m 600 ${
          config.sops.templates."iwd-ap".path
        } /var/lib/iwd/ap/rpi5nixos.ap";
        ExecStart = pkgs.writeShellScript "iwd-ap-start" ''
          set -eu
          for attempt in $(${pkgs.coreutils}/bin/seq 1 60); do
            if ${pkgs.iwd}/bin/iwctl device wlan0 show >/dev/null 2>&1; then
              ${pkgs.iwd}/bin/iwctl device wlan0 set-property Mode ap
              for ap_attempt in $(${pkgs.coreutils}/bin/seq 1 15); do
                if ${pkgs.iwd}/bin/iwctl ap wlan0 show >/dev/null 2>&1; then
                  exec ${pkgs.iwd}/bin/iwctl ap wlan0 start-profile rpi5nixos
                fi
                ${pkgs.coreutils}/bin/sleep 1
              done
            fi
            ${pkgs.coreutils}/bin/sleep 1
          done
          echo "iwd did not expose wlan0/AP after 60 seconds" >&2
          exit 1
        '';
        ExecStop = "${pkgs.iwd}/bin/iwctl ap wlan0 stop";
      };
    };
    # systemd-networkd.stopIfChanged = false;
    # Services that are only restarted might be not able to resolve when resolved is stopped before
    # systemd-resolved.stopIfChanged = false;
  };
  networking.interfaces = {
    end0 = {
      useDHCP = true;
    };
    wlan0 = {
      useDHCP = false;
      ipv4.addresses = [
        {
          address = "192.168.222.1";
          prefixLength = 24;
        }
      ];
    };
  };
  # iwd as AP — avoids brcmfmac P2P action frame crash (raspberrypi/linux#7033)
  networking.wireless.iwd = {
    enable = true;
    settings = {
      General.Country = "CN";
      Network.EnableIPv6 = true;
      General.EnableNetworkConfiguration = false;
    };
  };
  # iwd reads AP profiles from /var/lib/iwd/ap/<ssid>.ap. The service copies
  # the current sops-rendered profile before each start.
  systemd.tmpfiles.rules = [
    "d /var/lib/iwd 0755 root root -"
    "d /var/lib/iwd/ap 0700 root root -"
    "d /home/wenjin/Videos 0755 wenjin users -"
    "d /home/wenjin/Videos/amule 0775 wenjin users -"
    "d /home/wenjin/Videos/amule/Temp 0775 wenjin users -"
    "d /home/wenjin/Videos/aria2 0775 aria2 users -"
    # aria2 runs as its own user below the user's 0700 home directory.
    "a+ /home/wenjin - - - - u:aria2:--x,m::--x"
    "a+ /home/wenjin/aria2 - - - - u:aria2:rwx"
    "a+ /home/wenjin/Videos - - - - u:aria2:--x"
  ];

  networking.hostName = "rpi${config.boot.loader.raspberry-pi.variant}";

  boot.loader.raspberry-pi.bootloader = "kernel";
}
