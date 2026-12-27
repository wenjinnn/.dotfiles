{
  lib,
  config,
  pkgs,
  hostName ? null,
  ...
}:
let
  isWsl = hostName == "nixos-wsl";
  isMinidesk = hostName == "nixos-minidesk";
in
{
  # rime sync dir link to rclone dir
  xdg.dataFile = {
    "fcitx5/rime/sync" = {
      source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Sync/rime/";
    };
  };
  home.sessionVariables = {
    QT_IM_MODULE = "fcitx";
  }
  // lib.optionalAttrs isWsl {
    INPUT_METHOD = "fcitx";
  };
  # fcitx5
  i18n.inputMethod = {
    type = "fcitx5";
    enable = true;
    fcitx5 = {
      waylandFrontend = !isWsl;
      systemd.enable = !isWsl;
      addons =
        with pkgs;
        [
          (fcitx5-rime.override {
            rimeDataPkgs = [
              rime-data
            ]
            ++ lib.optionals (!isMinidesk) [
              nur.repos.xddxdd.rime-aurora-pinyin
              nur.repos.xddxdd.rime-custom-pinyin-dictionary
              nur.repos.xddxdd.rime-dict
              nur.repos.xddxdd.rime-ice
              nur.repos.xddxdd.rime-moegirl
              nur.repos.xddxdd.rime-zhwiki
            ];
          })
          fcitx5-mozc-ut
          fcitx5-gtk
        ]
        ++ lib.optionals isMinidesk [
          qt6Packages.fcitx5-chinese-addons
        ];
      settings = {
        inputMethod = {
          GroupOrder."0" = "Default";
          "Groups/0" = {
            Name = "Default";
            "Default Layout" = "us";
            DefaultIM = "keyboard-us";
          };
          "Groups/0/Items/0".Name = "keyboard-us";
          "Groups/0/Items/1".Name = "rime";
          "Groups/0/Items/2".Name = "mozc";
        }
        // lib.optionalAttrs isMinidesk {
          "Groups/0/Items/3".Name = "pinyin";
        };
        globalOptions = {
          Behavior = {
            ActiveByDefault = false;
          };
          # Windows reserves Win+Space, so use Ctrl+Space under WSLg.
          "Hotkey/TriggerKeys" = {
            "0" = if isWsl then "Control+space" else "Super+space";
          };
          "Hotkey/AltTriggerKeys" = {
            "0" = "Shift_L";
          };
          "Hotkey/PrevCandidate" = {
            "0" = "Shift+Tab";
          };
          "Hotkey/NextCandidate" = {
            "0" = "Tab";
          };
          "Hotkey/EnumerateGroupForwardKeys" = {
            "0" = if isWsl then "Control+space" else "Super+space";
          };
          "Hotkey/EnumerateGroupBackwardKeys" = {
            "0" = "Shift+Super+space";
          };
          Behavior = {
            PreeditEnabledByDefault = true;
            ShowInputMethodInformation = true;
            ShowInputMethodInformationWhenFocusIn = false;
            CompactInputMethodInformation = true;
            ShowFirstInputMethodInformation = true;
          };
        };
        addons = {
          classicui.globalSection.Theme = lib.mkForce "plasma";
          classicui.globalSection.PreferTextIcon = "True";
          # classicui.globalSection.UseDarkTheme = "True";
        };
      };

    };
  };

  programs.bash.bashrcExtra = lib.mkIf isWsl ''
    export INPUT_METHOD=fcitx GTK_IM_MODULE=fcitx QT_IM_MODULE=fcitx XMODIFIERS=@im=fcitx
    export SDL_IM_MODULE=fcitx GLFW_IM_MODULE=ibus
    unset WAYLAND_DISPLAY
  '';
  programs.zsh.envExtra = lib.mkIf isWsl ''
    export INPUT_METHOD=fcitx GTK_IM_MODULE=fcitx QT_IM_MODULE=fcitx XMODIFIERS=@im=fcitx
    export SDL_IM_MODULE=fcitx GLFW_IM_MODULE=ibus
    unset WAYLAND_DISPLAY
  '';

  systemd.user.services.fcitx5-daemon = lib.mkIf isWsl {
    Unit = {
      Description = "Fcitx5 input method for WSLg";
      After = [ "dbus.service" ];
    };
    Service = {
      ExecStart = "${config.i18n.inputMethod.package}/bin/fcitx5 --disable=waylandim --disable=wayland";
      Environment = [ "DISPLAY=:0" ];
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
