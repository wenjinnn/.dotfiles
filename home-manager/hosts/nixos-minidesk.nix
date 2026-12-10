{
  config,
  inputs,
  me,
  outputs,
  pkgs,
  ...
}:
let
  steamPowerConfig = "${config.home.homeDirectory}/.local/share/Steam/config/config.vdf";
  readSteamSuspendTimeout = pkgs.writeShellScript "read-steam-suspend-timeout" ''
    ${pkgs.gawk}/bin/awk -F '"' '/"IdleSuspendACSeconds"/ { print $4; exit }' "${steamPowerConfig}" 2>/dev/null || true
  '';
  steamIdleDaemon = pkgs.writeShellScript "gamescope-idle-from-steam" ''
    set -eu
    timeout="$(${readSteamSuspendTimeout})"
    if ! [[ "$timeout" =~ ^[0-9]+$ ]] || [ "$timeout" -eq 0 ]; then
      echo "Steam AC sleep timeout is disabled; Gamescope idle screen-off is not armed." >&2
      exit 0
    fi

    idle_config="$XDG_RUNTIME_DIR/gamescope-idle.toml"
    printf 'idle_timeout = %s\ndim_warning = 0\ncec = "off"\nwatch_hidraw = true\n' "$timeout" > "$idle_config"
    exec ${pkgs.gamescope-idle}/bin/gamescope-idle daemon --config "$idle_config"
  '';
  screenPowerSync = pkgs.writeShellScript "gamescope-external-screen-sync" ''
    set -u
    screen_state=awake
    wake_screen() {
      if [ "$screen_state" = asleep ]; then
        ${pkgs.gamescope}/bin/gamescopectl drm_sleep_external_screen 0 || true
      fi
    }
    trap wake_screen EXIT

    while true; do
      idle_state="$(${pkgs.gamescope-idle}/bin/gamescope-idle status 2>/dev/null || true)"
      if [ "$idle_state" = black ]; then
        if [ "$screen_state" != asleep ] && ${pkgs.gamescope}/bin/gamescopectl drm_sleep_external_screen 1; then
          screen_state=asleep
        fi
      elif [ "$screen_state" = asleep ] && ${pkgs.gamescope}/bin/gamescopectl drm_sleep_external_screen 0; then
        screen_state=awake
      fi
      ${pkgs.coreutils}/bin/sleep 1
    done
  '';
  steamSleepInhibitor = pkgs.writeShellScript "steam-sleep-inhibitor" ''
    set -eu
    timeout="$(${readSteamSuspendTimeout})"
    if [[ "$timeout" =~ ^[0-9]+$ ]] && [ "$timeout" -gt 0 ]; then
      exec ${pkgs.systemd}/bin/systemd-inhibit --what=sleep --mode=block --who=steam-power-screen-off --why="Steam idle sleep is mapped to display-off" -- ${pkgs.coreutils}/bin/sleep infinity
    fi
    exec ${pkgs.coreutils}/bin/sleep infinity
  '';
in
{
  imports = [
    inputs.sops-nix.homeManagerModules.sops
    outputs.homeManagerModules.starship
    outputs.homeManagerModules.tmux
    outputs.homeManagerModules.atuin
    outputs.homeManagerModules.llm
    outputs.homeManagerModules.easyeffects
    outputs.homeManagerModules.t3code
    ../syncthing.nix
  ];

  nixpkgs = {
    overlays = [
      outputs.overlays.additions
      outputs.overlays.modifications
    ];
    config.allowUnfree = true;
  };

  home = {
    username = me.username;
    homeDirectory = "/home/${me.username}";
    stateVersion = "26.05";
    sessionVariables.SOPS_SECRETS = "${config.home.homeDirectory}/.dotfiles/secrets.yaml";
  };

  programs.bash.enable = true;
  programs.btop = {
    enable = true;
    settings.vim_keys = true;
  };

  home.packages = [ pkgs.gamescope-idle ];

  systemd.user.services.easyeffects = {
    Install.WantedBy = [ "default.target" ];
    Service.Environment = [ "QT_QPA_PLATFORM=offscreen" ];
  };

  systemd.user.services.gamescope-idle = {
    Unit.Description = "Map Steam's AC sleep timeout to Gamescope display-off";
    Service = {
      ExecStart = steamIdleDaemon;
      Restart = "on-failure";
      RestartSec = "2s";
      Environment = [ "WAYLAND_DISPLAY=gamescope-0" ];
    };
    Install.WantedBy = [ "default.target" ];
  };

  systemd.user.services.gamescope-screen-power = {
    Unit = {
      Description = "Power off the external display when Gamescope is idle";
      After = [ "gamescope-idle.service" ];
    };
    Service = {
      ExecStart = screenPowerSync;
      Restart = "always";
      RestartSec = "2s";
      Environment = [ "WAYLAND_DISPLAY=gamescope-0" ];
    };
    Install.WantedBy = [ "default.target" ];
  };

  systemd.user.services.gamescope-sleep-inhibitor = {
    Unit.Description = "Prevent Steam's idle timer from suspending the minidesk";
    Service = {
      ExecStart = steamSleepInhibitor;
      Restart = "always";
      RestartSec = "2s";
    };
    Install.WantedBy = [ "default.target" ];
  };

  systemd.user.services.gamescope-power-config-reload = {
    Unit.Description = "Reload Steam-to-display idle mapping after Steam power settings change";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.systemd}/bin/systemctl --user restart gamescope-idle.service gamescope-sleep-inhibitor.service";
    };
  };

  systemd.user.paths.gamescope-power-config = {
    Unit.Description = "Watch Steam's power settings";
    Path = {
      PathChanged = steamPowerConfig;
      Unit = "gamescope-power-config-reload.service";
    };
    Install.WantedBy = [ "default.target" ];
  };

  sops = {
    defaultSopsFile = ../../secrets.yaml;
    age = {
      generateKey = false;
      keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
    };
    secrets = {
      ATUIN_KEY = { };
      DEEPSEEK_API_KEY = { };
      MIMO_API_KEY = { };
      GEMINI_API_KEY = { };
      OPENROUTER_API_KEY = { };
      SYNCTHING_GUI_PASSWORD = { };
    };
  };
}
